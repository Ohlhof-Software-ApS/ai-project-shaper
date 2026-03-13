import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter/material.dart';

class ProjectConfigEditorPage extends StatefulWidget {
  final String projectRootPath;

  const ProjectConfigEditorPage({
    super.key,
    required this.projectRootPath,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String projectRootPath,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProjectConfigEditorPage(projectRootPath: projectRootPath),
      ),
    );
  }

  @override
  State<ProjectConfigEditorPage> createState() => _ProjectConfigEditorPageState();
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

  bool _loading = true;
  bool _saving = false;

  List<String> _projectKindOptions = List<String>.from(_commonProjectKinds);
  String _selectedProjectKind = _commonProjectKinds.first;

  String _selectedCoreFolderOption = _commonCoreFolders.first;
  final Set<String> _selectedExtensions = <String>{};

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
    super.dispose();
  }

  Future<void> _loadConfig() async {
    setState(() => _loading = true);

    String projectName = '';
    String projectKind = _commonProjectKinds.first;
    String additionalInstructions = '';
    String coreFolder = 'lib';
    Set<String> allowedExtensions = {'.dart', '.md', '.yaml', '.yml'};

    try {
      final file = File('${widget.projectRootPath}/.ai_shaper.json');
      if (await file.exists()) {
        final content = await file.readAsString();
        final dynamic decoded = jsonDecode(content);
        if (decoded is Map<String, dynamic>) {
          final cfg = ProjectConfig.fromJson(decoded);
          projectName = (cfg.projectName ?? '').trim();
          projectKind = (cfg.projectKind ?? '').trim().isEmpty ? projectKind : cfg.projectKind!.trim();
          additionalInstructions = cfg.additionalAiInstructions ?? '';
          coreFolder = cfg.coreProjectFolderName.trim().isEmpty ? 'lib' : cfg.coreProjectFolderName.trim();

          final normalized = _normalizeExtensions(cfg.allowedFileExtensions);
          if (normalized.isNotEmpty) {
            allowedExtensions = normalized;
          }
        }
      }
    } catch (_) {
      // Graceful fallback to defaults by design.
    }

    if (!_projectKindOptions.contains(projectKind)) {
      _projectKindOptions = <String>[projectKind, ..._projectKindOptions];
    }

    _projectNameController.text = projectName;
    _additionalInstructionsController.text = additionalInstructions;
    _selectedProjectKind = projectKind;
    _selectedExtensions
      ..clear()
      ..addAll(allowedExtensions);

    if (_commonCoreFolders.contains(coreFolder)) {
      _selectedCoreFolderOption = coreFolder;
      _customCoreFolderController.clear();
    } else {
      _selectedCoreFolderOption = _customCoreFolderOption;
      _customCoreFolderController.text = coreFolder;
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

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
                  _buildSummaryCard(context),
                  const SizedBox(height: 16),
                  _buildProjectInfoSection(),
                  const SizedBox(height: 16),
                  _buildCoreFolderSection(),
                  const SizedBox(height: 16),
                  _buildExtensionsSection(context),
                  const SizedBox(height: 16),
                  _buildAdditionalInstructionsSection(),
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

  Widget _buildSummaryCard(BuildContext context) {
    final coreFolder = _effectiveCoreFolderName();
    final sortedExtensions = _sortedExtensions();

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Current Config Summary', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('projectName: ${_projectNameController.text.trim().isEmpty ? '(empty)' : _projectNameController.text.trim()}'),
            Text('projectKind: ${_selectedProjectKind.trim().isEmpty ? '(empty)' : _selectedProjectKind.trim()}'),
            Text('coreProjectFolderName: ${coreFolder.isEmpty ? '(empty)' : coreFolder}'),
            Text('allowedFileExtensions: ${sortedExtensions.length} selected'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: sortedExtensions
                  .map(
                    (e) => Chip(
                      label: Text(e),
                      onDeleted: () {
                        setState(() {
                          _selectedExtensions.remove(e);
                        });
                      },
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectInfoSection() {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Project Info', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: _projectNameController,
              onChanged: (_) => setState(() {}),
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
    );
  }

  Widget _buildCoreFolderSection() {
    final options = <String>[..._commonCoreFolders, _customCoreFolderOption];

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Core Project Folder', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _selectedCoreFolderOption,
              items: options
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
                labelText: 'coreProjectFolderName',
                border: OutlineInputBorder(),
              ),
            ),
            if (_selectedCoreFolderOption == _customCoreFolderOption) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _customCoreFolderController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Custom core folder name (e.g. lib, src)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExtensionsSection(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Allowed File Extensions', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Choose from common code/text extensions and add your own custom ones.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            ..._commonExtensions.map((ext) {
              final selected = _selectedExtensions.contains(ext);
              return CheckboxListTile(
                dense: true,
                value: selected,
                title: Text(ext),
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (value) {
                  setState(() {
                    if (value == true) {
                      _selectedExtensions.add(ext);
                    } else {
                      _selectedExtensions.remove(ext);
                    }
                  });
                },
              );
            }),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customExtensionController,
                    decoration: const InputDecoration(
                      labelText: 'Add custom extension (e.g. .graphql)',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _addCustomExtension(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _addCustomExtension,
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdditionalInstructionsSection() {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Additional AI Instructions', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: _additionalInstructionsController,
              onChanged: (_) => setState(() {}),
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'additionalAiInstructions',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addCustomExtension() {
    final raw = _customExtensionController.text.trim();
    if (raw.isEmpty) {
      _showSnack('Please enter an extension like ".dart".');
      return;
    }

    final normalized = raw.toLowerCase();
    if (!normalized.startsWith('.')) {
      _showSnack('Please include a leading dot, e.g. ".graphql".');
      return;
    }

    if (_selectedExtensions.contains(normalized)) {
      _showSnack('Extension "$normalized" is already added.');
      return;
    }

    setState(() {
      _selectedExtensions.add(normalized);
      _customExtensionController.clear();
    });

    _showSnack('Added extension "$normalized".');
  }

  Future<void> _saveAndClose() async {
    final coreFolder = _effectiveCoreFolderName();
    final coreError = _validateCoreFolderName(coreFolder);
    if (coreError != null) {
      _showSnack(coreError);
      return;
    }

    if (_selectedExtensions.isEmpty) {
      _showSnack('Please select at least one allowed file extension.');
      return;
    }

    setState(() => _saving = true);

    try {
      final payload = <String, dynamic>{
        'projectName': _projectNameController.text.trim(),
        'projectKind': _selectedProjectKind.trim(),
        'additionalAiInstructions': _additionalInstructionsController.text,
        'allowedFileExtensions': _sortedExtensions(),
        'coreProjectFolderName': coreFolder,
      };

      final file = File('${widget.projectRootPath}/.ai_shaper.json');
      await file.parent.create(recursive: true);

      final pretty = const JsonEncoder.withIndent('  ').convert(payload);
      await file.writeAsString('$pretty\n');

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to save config: $e');
      setState(() => _saving = false);
    }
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

  List<String> _sortedExtensions() {
    final list = _selectedExtensions.toList()..sort();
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

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
//TODO Refactor this editor into a scope-aware multi-source config editor. Extend page/show API to accept an optional `scopeFolderPath` representing the current selected folder context. On load, resolve effective merged config and source metadata from `ProjectConfigProvider`, and display: selected scope, nearest found override info (or explicit fallback-to-root info), merged effective config preview, and per-property source provenance. Implement source editing modes so root config is always editable, and contributing override sources are editable when present; default selected edit source should be the found override source when one exists, otherwise root. If there is only one relevant source, keep a simple editor presentation; if multiple sources exist, provide a compact source switch UI (dropdown/tab/toggle) and clearly label the currently edited file path. Root source editor keeps existing root fields. Override source editor only edits overridable fields and includes the two override checkboxes. Save behavior must write to the selected source file: root writes `.ai_shaper.json`, override writes `.ai_shaper_override.json` in that source folder. Override save must always persist a full valid schema (both bool flags + both value fields), allow empty instructions when checkbox true, and block save when `overrideAllowedFileExtensions == true` and selected extension list is empty.
//TODO Refactor `ProjectConfigEditorPage` into a scope-aware multi-source config editor. Extend `show(...)` + constructor with optional `scopeFolderPath`. On load, resolve `ResolvedProjectConfig` via `ProjectConfigProvider.getEffectiveResolvedConfig(projectRootPath, scopeFolderPath: ...)` and display: active scope path, merged effective values, and per-property provenance for `additionalAiInstructions` and `allowedFileExtensions`. Implement source editing modes: root source is always available, override source(s) are selectable when relevant. If only one source is relevant, keep a simplified UI; if multiple sources contribute/discovered, add compact source switcher (tabs/dropdown) with explicit “editing file: <path>” labeling. Default selected source to nearest found override when present, otherwise root. Root mode edits root fields (`projectName`, `projectKind`, `coreProjectFolderName`, plus root overridable values). Override mode edits only override fields and includes checkboxes `overrideAdditionalAiInstructions` + `overrideAllowedFileExtensions` with their value editors. Save rules: root source writes `.ai_shaper.json`; override source writes `.ai_shaper_override.json` in selected source folder using `ProjectConfigOverride.saveToFile(...)`. Enforce validation: block save when `overrideAllowedFileExtensions == true` and extension set is empty; allow empty instructions when `overrideAdditionalAiInstructions == true`. Always persist override full schema (both bools + both values).
