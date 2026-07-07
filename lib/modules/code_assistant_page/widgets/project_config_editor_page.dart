import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter/material.dart';

class ProjectConfigEditorPage extends StatefulWidget {
  final String projectRootPath;
  final String? scopeFolderPath;

  const ProjectConfigEditorPage({
    super.key,
    required this.projectRootPath,
    this.scopeFolderPath,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String projectRootPath,
    String? scopeFolderPath,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProjectConfigEditorPage(
          projectRootPath: projectRootPath,
          scopeFolderPath: scopeFolderPath,
        ),
      ),
    );
  }

  @override
  State<ProjectConfigEditorPage> createState() => _ProjectConfigEditorPageState();
}

enum _ConfigSourceType { root, override }

class _ConfigSource {
  final String id;
  final _ConfigSourceType type;
  final String filePath;
  final String label;

  const _ConfigSource({
    required this.id,
    required this.type,
    required this.filePath,
    required this.label,
  });
}

class _ProjectConfigEditorPageState extends State<ProjectConfigEditorPage> {
  static const List<String> _commonProjectKinds = <String>[
    'Flutter',
    'iOS SwiftUI',
    'Android Kotlin',
    'React',
    'Next.js',
    'Vue',
    'Angular',
    'Node.js API',
    'ASP .NET CORE',
    'Spring Boot',
    'Java Bootstrap',
    'Python FastAPI',
    'Go API',
    'Other',
  ];

  static const List<String> _commonCoreFolders = <String>[
    'lib',
    'src',
    'app',
    'web',
    'frontend',
    'backend',
    'server',
    'api',
    'client',
    'shared',
    'packages',
    'modules',
  ];

  static const String _customCoreFolderOption = '__custom__';
  static const String _rootSourceId = '__root_source__';

  static const List<String> _commonExtensions = <String>[
    '.dart',
    '.swift',
    '.kt',
    '.java',
    '.xml',
    '.gradle',
    '.m',
    '.mm',
    '.h',
    '.cpp',
    '.c',
    '.js',
    '.jsx',
    '.ts',
    '.tsx',
    '.html',
    '.css',
    '.scss',
    '.json',
    '.yaml',
    '.yml',
    '.md',
    '.sql',
  ];

  final TextEditingController _projectNameController = TextEditingController();
  final TextEditingController _additionalInstructionsController = TextEditingController();
  final TextEditingController _customExtensionController = TextEditingController();
  final TextEditingController _customCoreFolderController = TextEditingController();

  final TextEditingController _overrideInstructionsController = TextEditingController();
  final TextEditingController _overrideCustomExtensionController = TextEditingController();

  bool _loading = true;
  bool _saving = false;

  ResolvedProjectConfig? _resolved;

  // Active scope override creation/status state.
  String? _activeScopeOverrideTargetPath;
  bool _activeScopeIsProjectRoot = true;
  bool _activeScopeOverrideExists = false;
  bool _activeScopeCreateInProgress = false;

  List<String> _projectKindOptions = List<String>.from(_commonProjectKinds);
  String _selectedProjectKind = _commonProjectKinds.first;

  String _selectedCoreFolderOption = _commonCoreFolders.first;

  final Set<String> _selectedRootExtensions = <String>{};
  final Set<String> _selectedOverrideExtensions = <String>{};

  bool _overrideAdditionalAiInstructions = false;
  bool _overrideAllowedFileExtensions = false;

  List<_ConfigSource> _sources = const <_ConfigSource>[];
  String _selectedSourceId = _rootSourceId;

  final Map<String, ProjectConfigOverride> _loadedOverrideByPath = <String, ProjectConfigOverride>{};

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _projectNameController.dispose();
    _additionalInstructionsController.dispose();
    _customExtensionController.dispose();
    _customCoreFolderController.dispose();
    _overrideInstructionsController.dispose();
    _overrideCustomExtensionController.dispose();
    super.dispose();
  }

  Future<void> _loadConfig({String? preferredSourceId}) async {
    setState(() => _loading = true);

    try {
      final resolved = await ProjectConfigProvider.getEffectiveResolvedConfig(
        widget.projectRootPath,
        scopeFolderPath: widget.scopeFolderPath,
      );

      final rootCfg = resolved.rootConfig;

      _projectNameController.text = (rootCfg.projectName ?? '').trim();
      _selectedProjectKind = (rootCfg.projectKind ?? '').trim().isEmpty
          ? _commonProjectKinds.first
          : rootCfg.projectKind!.trim();
      _additionalInstructionsController.text = rootCfg.additionalAiInstructions ?? '';

      _projectKindOptions = List<String>.from(_commonProjectKinds);
      if (!_projectKindOptions.contains(_selectedProjectKind)) {
        _projectKindOptions.insert(0, _selectedProjectKind);
      }

      final coreFolder = rootCfg.coreProjectFolderName.trim().isEmpty ? 'lib' : rootCfg.coreProjectFolderName;
      if (_commonCoreFolders.contains(coreFolder)) {
        _selectedCoreFolderOption = coreFolder;
        _customCoreFolderController.clear();
      } else {
        _selectedCoreFolderOption = _customCoreFolderOption;
        _customCoreFolderController.text = coreFolder;
      }

      _selectedRootExtensions
        ..clear()
        ..addAll(_normalizeExtensions(rootCfg.allowedFileExtensions));

      final sources = <_ConfigSource>[
        _ConfigSource(
          id: _rootSourceId,
          type: _ConfigSourceType.root,
          filePath: resolved.rootConfigPath,
          label: 'Root config',
        ),
      ];

      final overridePaths = resolved.editableOverrideSourcePaths;
      for (final path in overridePaths) {
        sources.add(
          _ConfigSource(
            id: path,
            type: _ConfigSourceType.override,
            filePath: path,
            label: 'Override (${_relativePath(path)})',
          ),
        );
      }

      _loadedOverrideByPath.clear();
      for (final src in sources.where((s) => s.type == _ConfigSourceType.override)) {
        final folderPath = _parentPath(src.filePath);
        final cfg = await ProjectConfigOverride.loadForFolder(folderPath) ?? ProjectConfigOverride.empty();
        _loadedOverrideByPath[src.filePath] = cfg;
      }

      final activeScopeOverrideTargetPath = await ProjectConfigProvider.getScopeOverrideConfigFilePath(
        widget.projectRootPath,
        scopeFolderPath: resolved.scopeFolderPath,
        allowProjectRoot: true,
      );

      final activeScopeIsRoot = _samePath(resolved.scopeFolderPath, resolved.projectRootPath);
      bool activeScopeOverrideExists = false;
      if ((activeScopeOverrideTargetPath ?? '').trim().isNotEmpty) {
        activeScopeOverrideExists = await File(activeScopeOverrideTargetPath!).exists();
      }

      final selectedSourceId = _chooseSelectedSourceId(
        sources: sources,
        nearestOverridePath: resolved.nearestFoundOverridePath,
        preferredSourceId: preferredSourceId,
      );

      _resolved = resolved;
      _sources = sources;
      _selectedSourceId = selectedSourceId;
      _activeScopeOverrideTargetPath = activeScopeOverrideTargetPath;
      _activeScopeIsProjectRoot = activeScopeIsRoot;
      _activeScopeOverrideExists = activeScopeOverrideExists;

      _loadSelectedOverrideStateIfNeeded();
    } catch (e) {
      _showSnack('Failed to load config: $e');
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  String _chooseSelectedSourceId({
    required List<_ConfigSource> sources,
    required String? nearestOverridePath,
    String? preferredSourceId,
  }) {
    String selectedSourceId = _rootSourceId;

    final preferred = (preferredSourceId ?? '').trim();
    if (preferred.isNotEmpty) {
      final match = _findSourceByPath(sources, preferred);
      if (match != null) {
        return match.id;
      }
    }

    final current = _selectedSourceId.trim();
    if (current.isNotEmpty) {
      final byCurrentId = sources.where((s) => s.id == current).toList(growable: false);
      if (byCurrentId.isNotEmpty) {
        return byCurrentId.first.id;
      }
    }

    final nearest = (nearestOverridePath ?? '').trim();
    if (nearest.isNotEmpty) {
      final byNearest = _findSourceByPath(sources, nearest);
      if (byNearest != null) {
        return byNearest.id;
      }
    }

    if (sources.isNotEmpty) {
      final root = sources.where((s) => s.id == _rootSourceId).toList(growable: false);
      if (root.isNotEmpty) {
        selectedSourceId = root.first.id;
      } else {
        selectedSourceId = sources.first.id;
      }
    }

    return selectedSourceId;
  }

  _ConfigSource? _findSourceByPath(List<_ConfigSource> sources, String path) {
    for (final src in sources) {
      if (_samePath(src.id, path) || _samePath(src.filePath, path)) {
        return src;
      }
    }
    return null;
  }

  void _loadSelectedOverrideStateIfNeeded() {
    final src = _selectedSource;
    if (src == null || src.type != _ConfigSourceType.override) return;

    final cfg = _loadedOverrideByPath[src.filePath] ?? ProjectConfigOverride.empty();

    _overrideAdditionalAiInstructions = cfg.overrideAdditionalAiInstructions;
    _overrideInstructionsController.text = cfg.additionalAiInstructions;

    _overrideAllowedFileExtensions = cfg.overrideAllowedFileExtensions;
    _selectedOverrideExtensions
      ..clear()
      ..addAll(_normalizeExtensions(cfg.allowedFileExtensions));
  }

  _ConfigSource? get _selectedSource {
    for (final src in _sources) {
      if (src.id == _selectedSourceId) return src;
    }
    return _sources.isEmpty ? null : _sources.first;
  }

  bool get _isRootMode => _selectedSource?.type != _ConfigSourceType.override;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Project Config Editor'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildActiveConfigSelectionCard(context),
                  const SizedBox(height: 12),
                  if (_resolved != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Active Config: ${_resolved!.configName}', style: Theme.of(context).textTheme.headlineSmall),
                    ),
                  _buildScopeInfoCard(context),
                  const SizedBox(height: 12),
                  _buildActiveScopeOverrideCard(context),
                  const SizedBox(height: 12),
                  _buildEffectivePreviewCard(context),
                  const SizedBox(height: 12),
                  if (_sources.length > 1) ...[
                    _buildSourceSwitcherCard(context),
                    const SizedBox(height: 12),
                  ],
                  _buildEditingFileCard(context),
                  const SizedBox(height: 12),
                  if (_isRootMode) ...[
                    _buildRootEditor(context),
                  ] else ...[
                    _buildOverrideEditor(context),
                  ],
                  const SizedBox(height: 80),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _saving ? null : _saveAndClose,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save & Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveConfigSelectionCard(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Active Config Selection', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            FutureBuilder<List<ProjectConfigDescriptor>>(
              future: ProjectConfigProvider.listAvailableConfigs(widget.projectRootPath),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.red));
                }
                final configs = snapshot.data ?? [];
                if (configs.isEmpty) return const Text('No configs available.');

                final active = configs.firstWhere((c) => c.isActive, orElse: () => configs.first);

                return Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: active.name,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          labelText: 'Select Config',
                        ),
                        items: configs.map((c) => DropdownMenuItem<String>(
                          value: c.name,
                          child: Text(c.name),
                        )).toList(),
                        onChanged: (val) async {
                          if (val != null && val != active.name) {
                            try {
                              await ProjectConfigProvider.setActiveConfigForRoot(widget.projectRootPath, val);
                              _loadConfig();
                            } catch (e) {
                              _showSnack(e.toString());
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Create New Config'),
                      onPressed: () async {
                        final ctrl = TextEditingController();
                        final name = await showDialog<String>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Create New Config'),
                            content: TextField(
                              controller: ctrl,
                              decoration: const InputDecoration(labelText: 'Config Name'),
                              autofocus: true,
                              onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Create')),
                            ],
                          ),
                        );

                        if (name != null && name.isNotEmpty) {
                          try {
                            await ProjectConfigProvider.createNamedConfigFromDefault(widget.projectRootPath, name);
                            _loadConfig();
                          } catch (e) {
                            _showSnack(e.toString());
                          }
                        }
                      },
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeInfoCard(BuildContext context) {
    final resolved = _resolved;
    if (resolved == null) return const SizedBox.shrink();

    final nearest = resolved.nearestFoundOverridePath;
    final hasNearest = (nearest ?? '').trim().isNotEmpty;

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Scope Context', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Project root: ${_relativePath(resolved.projectRootPath)}'),
            Text('Active scope: ${_relativePath(resolved.scopeFolderPath)}'),
            const SizedBox(height: 6),
            if (hasNearest)
              Text('Nearest found override: ${_relativePath(nearest!)}')
            else
              Text(
                'No override found from active scope to root. Effective values fall back to root config.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveScopeOverrideCard(BuildContext context) {
    final target = (_activeScopeOverrideTargetPath ?? '').trim();
    final targetLabel = target.isEmpty ? '(unavailable)' : _relativePath(target);

    Widget action;
    Widget message;

    if (_activeScopeIsProjectRoot) {
      message = Text(
        'Active scope is the project root. Root overrides are intentionally not created/used by scope-merge rules.',
        style: Theme.of(context).textTheme.bodySmall,
      );

      action = ElevatedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.add),
        label: const Text('Create override in active scope'),
      );
    } else if (_activeScopeOverrideExists) {
      message = Text(
        'An override config already exists in the active scope.',
        style: Theme.of(context).textTheme.bodySmall,
      );

      action = ElevatedButton.icon(
        onPressed: target.isEmpty ? null : () => _switchToSourceByPath(target),
        icon: const Icon(Icons.edit),
        label: const Text('Edit scope override'),
      );
    } else {
      message = Text(
        'No override config exists in the active scope yet.',
        style: Theme.of(context).textTheme.bodySmall,
      );

      action = ElevatedButton.icon(
        onPressed: _activeScopeCreateInProgress ? null : _createOverrideInActiveScope,
        icon: _activeScopeCreateInProgress
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add),
        label: Text(_activeScopeCreateInProgress
            ? 'Creating override...'
            : 'Create override in active scope'),
      );
    }

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Active Scope Override', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SelectableText(
              'target: $targetLabel',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            message,
            const SizedBox(height: 12),
            action,
          ],
        ),
      ),
    );
  }

  void _switchToSourceByPath(String path) {
    final found = _findSourceByPath(_sources, path);
    if (found == null) {
      _showSnack('Could not switch to override source. Try reloading config.');
      return;
    }

    setState(() {
      _selectedSourceId = found.id;
      _loadSelectedOverrideStateIfNeeded();
    });
  }

  Future<void> _createOverrideInActiveScope() async {
    if (_activeScopeCreateInProgress) return;

    final resolved = _resolved;
    if (resolved == null) {
      _showSnack('Scope information unavailable.');
      return;
    }

    setState(() => _activeScopeCreateInProgress = true);

    try {
      final targetPath = await ProjectConfigProvider.getScopeOverrideConfigFilePath(
        widget.projectRootPath,
        scopeFolderPath: resolved.scopeFolderPath,
        allowProjectRoot: false,
      );

      if ((targetPath ?? '').trim().isEmpty) {
        _showSnack('Cannot create override in project root scope.');
        return;
      }

      final normalizedTarget = targetPath!.replaceAll('\\', '/').trim();
      if (normalizedTarget.isEmpty) {
        _showSnack('Invalid scope override target path.');
        return;
      }

      final targetFile = File(normalizedTarget);
      final exists = await targetFile.exists();

      if (!exists) {
        await ProjectConfigOverride.saveToFile(
          filePath: normalizedTarget,
          config: ProjectConfigOverride.empty(),
        );
      }

      await _loadConfig(preferredSourceId: normalizedTarget);

      if (!mounted) return;
      if (exists) {
        _showSnack('Scope override already existed. Switched to editor source.');
      } else {
        _showSnack('Created scope override: ${_relativePath(normalizedTarget)}');
      }
    } catch (e) {
      _showSnack('Failed to create scope override: $e');
    } finally {
      if (!mounted) return;
      setState(() => _activeScopeCreateInProgress = false);
    }
  }

  Widget _buildEffectivePreviewCard(BuildContext context) {
    final resolved = _resolved;
    if (resolved == null) return const SizedBox.shrink();

    final mergedExt = List<String>.from(resolved.effectiveAllowedFileExtensions)..sort();
    final effectiveAdditional = resolved.effectiveAdditionalAiInstructions.trim();

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Merged Effective Config', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('projectName: ${resolved.projectName.isEmpty ? '(empty)' : resolved.projectName}'),
            Text('projectKind: ${resolved.projectKind.isEmpty ? '(empty)' : resolved.projectKind}'),
            Text('coreProjectFolderName: ${resolved.coreProjectFolderName}'),
            const SizedBox(height: 8),
            Text(
              'additionalAiInstructions source: ${_relativePath(resolved.additionalAiInstructionsSourcePath)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Effective additionalAiInstructions (read-only)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.25),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: SelectableText(
                effectiveAdditional.isEmpty ? '(empty)' : effectiveAdditional,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'allowedFileExtensions source: ${_relativePath(resolved.allowedFileExtensionsSourcePath)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Effective allowedFileExtensions (read-only)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            if (mergedExt.isEmpty)
              Text(
                '(none configured)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: mergedExt
                    .map(
                      (e) => Chip(
                        label: Text(e),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(growable: false),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceSwitcherCard(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit Source', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedSourceId,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Choose source file to edit',
              ),
              items: _sources
                  .map((src) => DropdownMenuItem<String>(
                        value: src.id,
                        child: Text(src.label),
                      ))
                  .toList(growable: false),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedSourceId = value;
                  _loadSelectedOverrideStateIfNeeded();
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditingFileCard(BuildContext context) {
    final src = _selectedSource;
    if (src == null) return const SizedBox.shrink();

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Currently editing', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              src.type == _ConfigSourceType.root ? 'Root source' : 'Override source',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            SelectableText(
              'editing file: ${_relativePath(src.filePath)}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRootEditor(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Root Config Fields', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _projectNameController,
                  decoration: const InputDecoration(
                    labelText: 'projectName',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedProjectKind,
                  items: _projectKindOptions
                      .map((kind) => DropdownMenuItem<String>(
                            value: kind,
                            child: Text(kind),
                          ))
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedProjectKind = value);
                  },
                  decoration: const InputDecoration(
                    labelText: 'projectKind',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('coreProjectFolderName', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedCoreFolderOption,
                  items: <String>[..._commonCoreFolders, _customCoreFolderOption]
                      .map(
                        (value) => DropdownMenuItem<String>(
                          value: value,
                          child: Text(value == _customCoreFolderOption ? 'Custom…' : value),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _selectedCoreFolderOption = value);
                  },
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_selectedCoreFolderOption == _customCoreFolderOption) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _customCoreFolderController,
                    decoration: const InputDecoration(
                      labelText: 'Custom core folder (e.g. lib, src)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Root overridable values', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _additionalInstructionsController,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'additionalAiInstructions',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                _buildExtensionEditor(
                  title: 'allowedFileExtensions',
                  selected: _selectedRootExtensions,
                  customController: _customExtensionController,
                  onAddCustom: () => _addCustomExtension(
                    selectedSet: _selectedRootExtensions,
                    controller: _customExtensionController,
                  ),
                  enabled: true,
                  onToggle: (ext, selected) {
                    setState(() {
                      if (selected) {
                        _selectedRootExtensions.add(ext);
                      } else {
                        _selectedRootExtensions.remove(ext);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOverrideEditor(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Override Source Fields', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _overrideAdditionalAiInstructions,
              title: const Text('overrideAdditionalAiInstructions'),
              subtitle: const Text('When enabled, this source replaces root additional instructions.'),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                setState(() => _overrideAdditionalAiInstructions = v ?? false);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _overrideInstructionsController,
              enabled: _overrideAdditionalAiInstructions,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'additionalAiInstructions (override value)',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _overrideAllowedFileExtensions,
              title: const Text('overrideAllowedFileExtensions'),
              subtitle: const Text('When enabled, this source replaces root allowed extensions.'),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) {
                setState(() => _overrideAllowedFileExtensions = v ?? false);
              },
            ),
            const SizedBox(height: 8),
            _buildExtensionEditor(
              title: 'allowedFileExtensions (override value)',
              selected: _selectedOverrideExtensions,
              customController: _overrideCustomExtensionController,
              onAddCustom: () => _addCustomExtension(
                selectedSet: _selectedOverrideExtensions,
                controller: _overrideCustomExtensionController,
              ),
              enabled: _overrideAllowedFileExtensions,
              onToggle: (ext, selected) {
                setState(() {
                  if (selected) {
                    _selectedOverrideExtensions.add(ext);
                  } else {
                    _selectedOverrideExtensions.remove(ext);
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtensionEditor({
    required String title,
    required Set<String> selected,
    required TextEditingController customController,
    required VoidCallback onAddCustom,
    required bool enabled,
    required void Function(String ext, bool selected) onToggle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _commonExtensions.map((ext) {
            final isSelected = selected.contains(ext);
            return FilterChip(
              selected: isSelected,
              label: Text(ext),
              onSelected: enabled ? (v) => onToggle(ext, v) : null,
            );
          }).toList(growable: false),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: customController,
                enabled: enabled,
                decoration: const InputDecoration(
                  labelText: 'Add custom extension (e.g. .graphql)',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  if (enabled) onAddCustom();
                },
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: enabled ? onAddCustom : null,
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }

  void _addCustomExtension({
    required Set<String> selectedSet,
    required TextEditingController controller,
  }) {
    final raw = controller.text.trim();
    if (raw.isEmpty) {
      _showSnack('Please enter an extension like ".dart".');
      return;
    }

    var normalized = raw.toLowerCase();
    if (!normalized.startsWith('.')) normalized = '.$normalized';

    if (selectedSet.contains(normalized)) {
      _showSnack('Extension "$normalized" is already selected.');
      return;
    }

    setState(() {
      selectedSet.add(normalized);
      controller.clear();
    });
  }

  Future<void> _saveAndClose() async {
    final src = _selectedSource;
    if (src == null) {
      _showSnack('No source selected.');
      return;
    }

    setState(() => _saving = true);

    try {
      if (src.type == _ConfigSourceType.root) {
        await _saveRootConfig();
      } else {
        await _saveOverrideConfig(src.filePath);
      }

      await ProjectConfigProvider.setCurrentForRoot(
        widget.projectRootPath,
        scopeFolderPath: _resolved?.scopeFolderPath ?? widget.scopeFolderPath,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      _showSnack('Failed to save config: $e');
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _saveRootConfig() async {
    final coreFolder = _effectiveCoreFolderName();
    final coreError = _validateCoreFolderName(coreFolder);
    if (coreError != null) {
      throw Exception(coreError);
    }

    if (_selectedRootExtensions.isEmpty) {
      throw Exception('Please select at least one allowed file extension for root config.');
    }

    final payload = <String, dynamic>{
      'projectName': _projectNameController.text.trim(),
      'projectKind': _selectedProjectKind.trim(),
      'additionalAiInstructions': _additionalInstructionsController.text,
      'allowedFileExtensions': _sortedExtensions(_selectedRootExtensions),
      'coreProjectFolderNames': [coreFolder],
    };

    final file = File('${widget.projectRootPath}/.ai_shaper.json');
    await file.parent.create(recursive: true);

    final pretty = const JsonEncoder.withIndent('  ').convert(payload);
    await file.writeAsString('$pretty\n');
  }

  Future<void> _saveOverrideConfig(String filePath) async {
    if (_overrideAllowedFileExtensions && _selectedOverrideExtensions.isEmpty) {
      throw Exception(
        'overrideAllowedFileExtensions is true but allowedFileExtensions is empty. Select at least one extension.',
      );
    }

    final cfg = ProjectConfigOverride(
      overrideAdditionalAiInstructions: _overrideAdditionalAiInstructions,
      additionalAiInstructions: _overrideInstructionsController.text,
      overrideAllowedFileExtensions: _overrideAllowedFileExtensions,
      allowedFileExtensions: _sortedExtensions(_selectedOverrideExtensions),
    );

    await ProjectConfigOverride.saveToFile(
      filePath: filePath,
      config: cfg,
    );

    _loadedOverrideByPath[filePath] = cfg;
  }

  String _effectiveCoreFolderName() {
    if (_selectedCoreFolderOption == _customCoreFolderOption) {
      return _customCoreFolderController.text.trim();
    }
    return _selectedCoreFolderOption.trim();
  }

  String? _validateCoreFolderName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Core folder name cannot be empty.';
    if (v.contains('/') || v.contains('\\')) {
      return 'Core folder name must be a folder name only (no slashes).';
    }
    return null;
  }

  List<String> _sortedExtensions(Set<String> source) {
    final list = source.toList()..sort();
    return list;
  }

  Set<String> _normalizeExtensions(Iterable<String> extensions) {
    final out = <String>{};
    for (final raw in extensions) {
      var ext = raw.trim().toLowerCase();
      if (ext.isEmpty) continue;
      if (!ext.startsWith('.')) ext = '.$ext';
      out.add(ext);
    }
    return out;
  }

  String _relativePath(String path) {
    final root = widget.projectRootPath.replaceAll('\\', '/').trim();
    final p = path.replaceAll('\\', '/').trim();

    if (p == root) return '.';
    if (p.startsWith('$root/')) {
      return p.substring(root.length + 1);
    }

    return p;
  }

  String _parentPath(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    if (idx <= 0) return norm;
    return norm.substring(0, idx);
  }

  bool _samePath(String a, String b) {
    String normalize(String p) {
      var n = p.replaceAll('\\', '/').trim();
      while (n.endsWith('/') && n.length > 1) {
        n = n.substring(0, n.length - 1);
      }
      return n;
    }

    return normalize(a) == normalize(b);
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
//TODO Refactor the root-config editing mode to edit `coreProjectFolderNames` as a true list. Load all configured folder paths from the active root config, display them as editable/removable rows, and provide an add-folder control. Accept nested project-relative folder paths with one or more `/` separators, e.g. `lib/module_1` and `lib/module_2/sub/area`. Reject absolute paths, empty paths, leading/trailing slash empty segments, repeated slash empty segments such as `lib//x`, and `.` or `..` path segments. Preserve slash semantics exactly. Remove the single-folder dropdown/custom-field root editor and replace all labels mentioning `coreProjectFolderName` with `coreProjectFolderNames`. When saving root config, write to the currently selected root source file path (`_selectedSource.filePath` / resolved root config path), so saving an active named config such as `.ai_shaper_frontend.json` updates that file and does not overwrite `.ai_shaper.json`. Newly saved root configs must write only `coreProjectFolderNames`, not legacy `coreProjectFolderName`. Keep config listing/switching/creation behavior and the full active config label in the editor.
//TODO Update `ProjectConfigEditorPage`: 1. Fix the named config save target: In `_saveRootConfig()`, write the JSON to `_selectedSource?.filePath ?? '${widget.projectRootPath}/.ai_shaper.json'` instead of hardcoding `.ai_shaper.json`. This ensures named configs are updated in-place. 2. Refactor the UI for `coreProjectFolderNames` to support a true list of folder paths. Maintain a `List<String>` in state. Allow the user to add multiple folders and remove them. Allow nested paths with slashes (e.g. `lib/module_1`). Reject absolute paths, empty paths, and relative segments (`.`, `..`). Remove the old `_selectedCoreFolderOption` and single custom folder text field. Save this list to the `coreProjectFolderNames` field when saving.
