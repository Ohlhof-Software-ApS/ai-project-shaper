import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/import/blueprint_import.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/ui/blocker_sheet.dart';
import 'package:ai_project_shaper/v2/ui/micro_shaper_page.dart';
import 'package:ai_project_shaper/v2/workspace/project_recipes.dart';
import 'package:ai_project_shaper/v2/workspace/shaper_config_writer.dart';
import 'package:ai_project_shaper/v2/workspace/workspace_bootstrapper.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2.1: the Create-workspace wizard — from an empty
/// ai_projects folder to a bootstrapped workspace. Import a blueprint (or
/// type the rows), review the recipe commands, Create → the bootstrap
/// blockers run in the embedded sheet → Open workspace with the imported
/// intent prefilled in the Micro Shaper page.
class WorkspaceCreateView extends StatefulWidget {
  const WorkspaceCreateView({super.key, this.initialPaste});

  /// Blueprint text pre-filled into the import field (imported on open).
  final String? initialPaste;

  static Future<void> show(BuildContext context, {String? initialPaste}) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => WorkspaceCreateView(initialPaste: initialPaste),
      ),
    );
  }

  @override
  State<WorkspaceCreateView> createState() => _WorkspaceCreateViewState();
}

/// Editable state of one project row.
class _ProjectRow {
  final int id;
  final TextEditingController folder;
  final TextEditingController role;
  final TextEditingController gate;
  ProjectKind kind;
  bool existing;
  bool gateEdited;

  _ProjectRow({
    required this.id,
    String folder = '',
    this.kind = ProjectKind.dartShelfApi,
    String role = '',
    this.existing = false,
    String gate = '',
  })  : folder = TextEditingController(text: folder),
        role = TextEditingController(text: role),
        gate = TextEditingController(text: gate.trim().isEmpty ? kind.defaultGateCommand : gate.trim()),
        gateEdited = gate.trim().isNotEmpty && gate.trim() != kind.defaultGateCommand;

  factory _ProjectRow.from(WorkspaceProject p, int id) => _ProjectRow(
        id: id,
        folder: p.folder,
        kind: p.kind,
        role: p.role,
        existing: p.isExisting,
        gate: p.gateCommand,
      );

  void dispose() {
    folder.dispose();
    role.dispose();
    gate.dispose();
  }
}

/// The editable command of one recipe step of one row.
class _StepEdit {
  final TextEditingController ctrl;
  bool edited = false;

  _StepEdit(String text) : ctrl = TextEditingController(text: text);
}

class _WorkspaceCreateViewState extends State<WorkspaceCreateView> {
  final TextEditingController _pasteCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final List<_ProjectRow> _rows = <_ProjectRow>[];
  final Map<String, _StepEdit> _steps = <String, _StepEdit>{};

  int _nextRowId = 0;
  BlueprintImport? _import;
  bool _creating = false;
  Workspace? _created;

  /// null = checking.
  List<String>? _problems;
  int _checkSeq = 0;
  bool _watching = false;

  String get _root => WorkspaceBootstrapper.workspaceRoot;

  @override
  void initState() {
    super.initState();
    final paste = (widget.initialPaste ?? '').trim();
    if (paste.isNotEmpty) {
      _pasteCtrl.text = paste;
      _applyImport(BlueprintImport.parse(paste));
    } else {
      _rows.add(_ProjectRow(id: _nextRowId++));
    }
  }

  @override
  void dispose() {
    if (_watching) BlockerStore.instance.tasksNotifier.removeListener(_onTasksChanged);
    _pasteCtrl.dispose();
    _nameCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    for (final e in _steps.values) {
      e.ctrl.dispose();
    }
    super.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    WorkPlanUi.snack(context, msg, error: error);
  }

  // ---------------------------------------------------------------------
  // Import
  // ---------------------------------------------------------------------

  void _importBlueprint() {
    final text = _pasteCtrl.text.trim();
    if (text.isEmpty) {
      _snack('Paste the blueprint JSON (or its markdown export) first.', error: true);
      return;
    }
    final imp = BlueprintImport.parse(text);
    setState(() => _applyImport(imp));
    _snack('Imported ${imp.label}.', error: imp.proposals.isEmpty);
  }

  void _applyImport(BlueprintImport imp) {
    _import = imp;
    if (imp.proposals.isNotEmpty) {
      for (final r in _rows) {
        r.dispose();
      }
      _rows.clear();
      for (final p in imp.proposals) {
        _rows.add(_ProjectRow.from(p, _nextRowId++));
      }
      if (imp.suggestedName.isNotEmpty) _nameCtrl.text = imp.suggestedName;
    } else if (_rows.isEmpty) {
      _rows.add(_ProjectRow(id: _nextRowId++));
    }
  }

  void _clearImport() {
    setState(() {
      _pasteCtrl.clear();
      _import = null;
    });
  }

  // ---------------------------------------------------------------------
  // Draft
  // ---------------------------------------------------------------------

  WorkspaceProject _projectOf(_ProjectRow r) => WorkspaceProject(
        folder: v2NormRel(r.folder.text.trim()),
        kind: r.kind,
        role: r.role.text.trim(),
        isExisting: r.existing,
        gateCommand: r.gate.text.trim(),
      );

  ProjectRecipe _recipeFor(_ProjectRow r) {
    final folder = v2NormRel(r.folder.text.trim());
    return ProjectRecipe.forKind(r.kind, folder.isEmpty ? '<folder>' : folder, gateCommand: r.gate.text.trim());
  }

  _StepEdit _stepEdit(_ProjectRow r, RecipeStep step) {
    final e = _steps.putIfAbsent('${r.id}/${step.title}', () => _StepEdit(step.command));
    if (!e.edited && e.ctrl.text != step.command) e.ctrl.text = step.command;
    return e;
  }

  WorkspaceDraft _draft() {
    final projects = _rows.map(_projectOf).toList(growable: false);
    final folders = projects.map((p) => p.folder).where((f) => f.isNotEmpty).toSet();

    final overrides = <String, String>{};
    for (final r in _rows) {
      final folder = v2NormRel(r.folder.text.trim());
      if (folder.isEmpty) continue;
      for (final step in _recipeFor(r).steps(isExisting: r.existing)) {
        if (!step.isCommand) continue;
        final e = _steps['${r.id}/${step.title}'];
        if (e == null || !e.edited) continue;
        final text = e.ctrl.text.trim();
        if (text.isEmpty || text == step.command) continue;
        overrides[ProjectRecipe.overrideKey(folder, step.title)] = text;
      }
    }

    final imp = _import;
    return WorkspaceDraft(
      name: _nameCtrl.text.trim(),
      projects: projects,
      commandOverrides: overrides,
      intentSeed: imp?.intentText ?? '',
      coreRisk: imp?.coreRisk ?? '',
      blueprintSource: imp?.source ?? '',
      extraTasks: imp == null
          ? const <BlockerTask>[]
          : BlueprintImport.resolveCwd(imp.manualTasks, workspaceRoot: _root, knownFolders: folders),
    );
  }

  // ---------------------------------------------------------------------
  // Create / bootstrap / open
  // ---------------------------------------------------------------------

  Future<void> _create() async {
    if (_creating) return;
    final draft = _draft();
    final problems = WorkspaceBootstrapper.validate(draft);
    if (problems.isNotEmpty) {
      _snack('Fix the draft first: ${problems.first}', error: true);
      return;
    }

    setState(() => _creating = true);
    try {
      final ws = await WorkspaceBootstrapper.create(draft);
      if (!mounted) return;
      setState(() {
        _created = ws;
        _creating = false;
      });
      if (!_watching) {
        BlockerStore.instance.tasksNotifier.addListener(_onTasksChanged);
        _watching = true;
      }
      _snack('Workspace "${ws.name}" created — run the bootstrap tasks below, then Open workspace.');
      await _recheck();
    } catch (e) {
      if (mounted) setState(() => _creating = false);
      _snack('$e', error: true);
    }
  }

  void _onTasksChanged() {
    if (_created == null) return;
    _recheck();
  }

  Future<void> _recheck() async {
    final ws = _created;
    if (ws == null) return;
    final seq = ++_checkSeq;
    if (mounted) setState(() => _problems = null);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (seq != _checkSeq) return;

    List<String> problems;
    try {
      problems = await WorkspaceBootstrapper.bootstrapProblems(ws.anchorRoot);
    } catch (e) {
      problems = <String>['Check failed: $e'];
    }
    if (!mounted || seq != _checkSeq) return;
    setState(() => _problems = problems);
  }

  void _open() {
    final ws = _created;
    if (ws == null) return;
    currentGlobalEditorRootPath = ws.anchorRoot;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          'Workspace "${ws.name}" opened in Micro Shaper v2. Re-select "${ws.name}" in the main page project picker to show the anchor there.'),
      duration: const Duration(seconds: 6),
    ));
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MicroShaperPage(
          rootPath: ws.anchorRoot,
          initialIntent: ws.intentSeed.trim().isEmpty ? null : ws.intentSeed,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: Text(created == null ? 'Create workspace' : 'Workspace ${created.name} — bootstrap'),
      ),
      body: created == null ? _formBody(context) : _bootstrapBody(context, created),
      bottomNavigationBar: created == null ? _formBar(context) : _bootstrapBar(context),
    );
  }

  // --- form ---

  Widget _formBody(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _importCard(context),
        _workspaceCard(context),
        _recipesCard(context),
      ],
    );
  }

  Widget _formBar(BuildContext context) {
    final problems = WorkspaceBootstrapper.validate(_draft());
    final theme = Theme.of(context);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              problems.isEmpty
                  ? 'Anchor: $_root/${_nameCtrl.text.trim()} · ${_rows.length} project(s) · config + gates + bootstrap tasks are written on Create.'
                  : '${problems.length} problem(s) — see the workspace card.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: problems.isEmpty ? null : theme.colorScheme.error),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: _creating ? null : () => Navigator.of(context).maybePop(),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: _creating || problems.isNotEmpty ? null : _create,
            icon: _creating
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.create_new_folder_outlined, size: 18),
            label: Text(_creating ? 'Creating…' : 'Create workspace'),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, String title, {required Widget child, IconData? icon, Widget? trailing}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }

  Widget _importCard(BuildContext context) {
    final theme = Theme.of(context);
    final imp = _import;
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);

    return _card(
      context,
      'A) Import blueprint (optional)',
      icon: Icons.file_download_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Paste the backoffice blueprint_json (SELECT blueprint_json FROM plans WHERE plan_id = …) or its markdown export. Projects become rows, the requirements become the intent seed with the "plan your own micro WPs" header, manual tasks become blocker tasks; setup/dependency/hosting tasks are skipped with a warning each.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pasteCtrl,
            minLines: 4,
            maxLines: 10,
            style: mono,
            decoration: const InputDecoration(
              labelText: 'blueprint_json or markdown export',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _importBlueprint,
                icon: const Icon(Icons.file_download_outlined, size: 18),
                label: const Text('Import blueprint'),
              ),
              TextButton.icon(
                onPressed: _clearImport,
                icon: const Icon(Icons.clear, size: 18),
                label: const Text('Clear'),
              ),
              if (imp != null) ...[
                WorkPlanUi.chip(context, imp.label, icon: Icons.description_outlined),
                WorkPlanUi.chip(context, '${imp.commandTaskCount} command task(s)', icon: Icons.terminal),
              ],
            ],
          ),
          if (imp != null && imp.coreRisk.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Core risk (goes to the checkpoint): ${imp.coreRisk.trim()}', style: theme.textTheme.bodySmall),
          ],
          if (imp != null && imp.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade700.withOpacity(0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${imp.warnings.length} warning(s)',
                      style: theme.textTheme.labelLarge?.copyWith(color: Colors.amber.shade900)),
                  for (final w in imp.warnings) Text('• $w', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
          if (imp != null && imp.manualTasks.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Blocker tasks from the blueprint (${imp.manualTasks.length})', style: theme.textTheme.labelLarge),
            for (final t in imp.manualTasks)
              Text(
                '• [${t.kind.label}] ${t.title}${t.projectName.isEmpty ? '' : ' → ${t.projectName}'}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }

  Widget _workspaceCard(BuildContext context) {
    final theme = Theme.of(context);
    final problems = WorkspaceBootstrapper.validate(_draft());

    return _card(
      context,
      'B) Workspace',
      icon: Icons.folder_special_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The anchor folder $_root/<name> holds only .ai_shaper.json + summary.md; every project is a sibling folder directly under $_root. Existing rows must already live there.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Workspace name (anchor folder — lowercase, digits, _ or -)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text('Projects (${_rows.length})', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          for (var i = 0; i < _rows.length; i++) _rowEditor(context, _rows[i]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _rows.add(_ProjectRow(id: _nextRowId++))),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add project'),
            ),
          ),
          if (problems.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final p in problems)
              Text('• $p', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          ] else ...[
            const SizedBox(height: 6),
            Text('Draft is valid.', style: theme.textTheme.bodySmall?.copyWith(color: Colors.green.shade700)),
          ],
        ],
      ),
    );
  }

  Widget _rowEditor(BuildContext context, _ProjectRow r) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child: TextField(
              controller: r.folder,
              decoration: const InputDecoration(
                  labelText: 'folder', border: OutlineInputBorder(), isDense: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<ProjectKind>(
              value: r.kind,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(labelText: 'kind', border: OutlineInputBorder(), isDense: true),
              items: [
                for (final k in ProjectKind.values)
                  DropdownMenuItem(value: k, child: Text(k.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (k) {
                if (k == null) return;
                setState(() {
                  r.kind = k;
                  if (!r.gateEdited) r.gate.text = k.defaultGateCommand;
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: r.role,
              decoration: const InputDecoration(
                  labelText: 'role (what it is in the system)', border: OutlineInputBorder(), isDense: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Existing project: no scaffold/seed/git tasks, only scopes, gate and a verify task. Must live directly under $_root.',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(value: r.existing, onChanged: (v) => setState(() => r.existing = v ?? false)),
                const Text('existing'),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove row',
            icon: const Icon(Icons.close, size: 18),
            onPressed: _rows.length <= 1
                ? null
                : () => setState(() {
                      _rows.remove(r);
                      r.dispose();
                    }),
          ),
        ],
      ),
    );
  }

  Widget _recipesCard(BuildContext context) {
    final theme = Theme.of(context);
    return _card(
      context,
      'C) Recipes (bootstrap tasks per project)',
      icon: Icons.receipt_long_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Commands run via /bin/sh in the folder shown; non-interactive only. Edit a command here or later in the blocker sheet; the gate string is written to v2_config.json.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final r in _rows) _recipeTile(context, r),
        ],
      ),
    );
  }

  Widget _recipeTile(BuildContext context, _ProjectRow r) {
    final theme = Theme.of(context);
    final folder = v2NormRel(r.folder.text.trim());
    final label = folder.isEmpty ? '(folder?)' : folder;
    final recipe = _recipeFor(r);
    final steps = recipe.steps(isExisting: r.existing);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        key: ValueKey('recipe_${r.id}'),
        leading: const Icon(Icons.folder_outlined),
        title: Text('$label · ${r.kind.label}${r.existing ? ' · existing' : ''}', style: theme.textTheme.titleSmall),
        subtitle: Text(
          '${steps.length} step(s)${r.existing ? ' (verify only)' : ''} · scopes ${recipe.writableScopes.join(', ')}',
          style: theme.textTheme.bodySmall,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: r.gate,
            style: mono,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'gate command (runs in the project root after every WP apply)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() => r.gateEdited = true),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in recipe.writableScopes) WorkPlanUi.chip(context, '@rw:$label/$s', icon: Icons.edit_outlined),
              for (final n in recipe.readOnlyFileNames)
                WorkPlanUi.chip(context, '$n (RO)', color: Colors.blueGrey, icon: Icons.lock_outline),
              WorkPlanUi.chip(context, recipe.allowedExtensions.join(' ')),
            ],
          ),
          const SizedBox(height: 10),
          if (steps.isEmpty)
            Text('No bootstrap steps for this row.', style: theme.textTheme.bodySmall)
          else
            for (var i = 0; i < steps.length; i++) _stepEditor(context, r, steps[i], i + 1, label),
        ],
      ),
    );
  }

  Widget _stepEditor(BuildContext context, _ProjectRow r, RecipeStep step, int number, String folderLabel) {
    final theme = Theme.of(context);
    final cwd = step.cwdIsWorkspaceRoot ? _root : '$_root/$folderLabel';
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.35);

    if (!step.isCommand) {
      final files = step.seedFiles.keys.toList()..sort();
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('$number. ${step.title}', style: theme.textTheme.labelLarge)),
                WorkPlanUi.chip(context, 'safe (seed files)',
                    color: Colors.green.shade700, icon: Icons.verified_user_outlined),
              ],
            ),
            if (step.reason.isNotEmpty) Text(step.reason, style: theme.textTheme.bodySmall),
            Text('writes under $cwd: ${files.join(', ')}', style: mono),
          ],
        ),
      );
    }

    final edit = _stepEdit(r, step);
    final command = edit.ctrl.text.trim();
    final reason = BlockerCommandPolicy.reason(command);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('$number. ${step.title}', style: theme.textTheme.labelLarge)),
              if (reason == null)
                WorkPlanUi.chip(context, 'safe', color: Colors.green.shade700, icon: Icons.verified_user_outlined)
              else
                WorkPlanUi.chip(context, 'needs click: $reason',
                    color: Colors.amber.shade800, icon: Icons.touch_app_outlined),
              if (edit.edited)
                IconButton(
                  tooltip: 'Reset to the recipe command',
                  icon: const Icon(Icons.restart_alt, size: 18),
                  onPressed: () => setState(() {
                    edit.edited = false;
                    edit.ctrl.text = step.command;
                  }),
                ),
            ],
          ),
          if (step.reason.isNotEmpty) Text(step.reason, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          TextField(
            controller: edit.ctrl,
            style: mono,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'command · cwd: $cwd',
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() => edit.edited = true),
          ),
        ],
      ),
    );
  }

  // --- bootstrap ---

  Widget _bootstrapBody(BuildContext context, Workspace ws) {
    final theme = Theme.of(context);
    final problems = _problems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.folder_special_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text('Workspace ${ws.name} created', style: theme.textTheme.titleSmall)),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Anchor: ${ws.anchorRoot}', style: theme.textTheme.bodySmall),
                Text('Config written: ${ws.anchorRoot}/${ShaperConfigWriter.configFileName} (+ summary.md)',
                    style: theme.textTheme.bodySmall),
                Text('Gates written to v2_config.json:', style: theme.textTheme.bodySmall),
                for (final p in ws.projects)
                  Text(
                    '• ${p.folder} (${p.kind.label}${p.isExisting ? ', existing' : ''}): ${p.gateCommand.trim().isEmpty ? '(no gate)' : p.gateCommand.trim()}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (ws.hasBlueprint)
                  Text('Blueprint intent seed (${ws.blueprintSource}) is prefilled when you open the workspace.',
                      style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
                Text(
                  'Run the bootstrap tasks below in order (scaffold → dependencies → seeds → git init → verify). Open workspace unlocks once every bootstrap task is done or skipped, the project folders exist and the anchor config resolves.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        if (problems != null && problems.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.error.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.colorScheme.error.withOpacity(0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Not ready to open (${problems.length})',
                    style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.error)),
                for (final p in problems)
                  Text('• $p', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(child: BlockerSheetBody(anchorRoot: ws.anchorRoot, embedded: true)),
      ],
    );
  }

  Widget _bootstrapBar(BuildContext context) {
    final theme = Theme.of(context);
    final problems = _problems;
    final ready = problems != null && problems.isEmpty;
    final String status;
    if (problems == null) {
      status = 'Checking bootstrap state…';
    } else if (problems.isEmpty) {
      status = 'Ready — bootstrap tasks done, project folders exist, anchor config resolves.';
    } else {
      status = '${problems.length} problem(s) — run the open tasks, then re-check.';
    }

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              status,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: ready ? Colors.green.shade700 : (problems == null ? null : theme.colorScheme.error)),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
          IconButton(
            tooltip: 'Re-check bootstrap state',
            icon: const Icon(Icons.refresh),
            onPressed: _recheck,
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: ready ? _open : null,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Open workspace'),
          ),
        ],
      ),
    );
  }
}
