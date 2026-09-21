import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';
import 'package:ai_project_shaper/v2/workspace/manifest_reader.dart';
import 'package:ai_project_shaper/v2/workspace/project_recipes.dart';
import 'package:ai_project_shaper/v2/workspace/shaper_config_writer.dart';

/// Micro Shaper v2.1: what the Create-workspace wizard collects before
/// [WorkspaceBootstrapper.create] runs — the rows, command overrides
/// (`'<project>/<step title>'` → command), the blueprint seed for the intent
/// field, the core risk and extra blocker tasks (blueprint manual tasks).
class WorkspaceDraft {
  final String name;
  final List<WorkspaceProject> projects;
  final Map<String, String> commandOverrides;
  final String intentSeed;
  final String coreRisk;

  /// `json` | `markdown` | ''.
  final String blueprintSource;
  final List<BlockerTask> extraTasks;

  const WorkspaceDraft({
    required this.name,
    this.projects = const <WorkspaceProject>[],
    this.commandOverrides = const <String, String>{},
    this.intentSeed = '',
    this.coreRisk = '',
    this.blueprintSource = '',
    this.extraTasks = const <BlockerTask>[],
  });

  /// `<kAiProjectsFolderPath>/<name>` — where the anchor will live.
  String get anchorRoot => '${WorkspaceBootstrapper.workspaceRoot}/${name.trim()}';

  WorkspaceDraft copyWith({
    String? name,
    List<WorkspaceProject>? projects,
    Map<String, String>? commandOverrides,
    String? intentSeed,
    String? coreRisk,
    String? blueprintSource,
    List<BlockerTask>? extraTasks,
  }) {
    return WorkspaceDraft(
      name: name ?? this.name,
      projects: projects ?? this.projects,
      commandOverrides: commandOverrides ?? this.commandOverrides,
      intentSeed: intentSeed ?? this.intentSeed,
      coreRisk: coreRisk ?? this.coreRisk,
      blueprintSource: blueprintSource ?? this.blueprintSource,
      extraTasks: extraTasks ?? this.extraTasks,
    );
  }
}

/// Micro Shaper v2.1: the deterministic machine behind Create workspace —
/// validates the draft, fills recipe defaults, writes anchor config + gates,
/// saves the workspace and emits the bootstrap blocker tasks. No AI.
class WorkspaceBootstrapper {
  WorkspaceBootstrapper._();

  /// Folder-safe names: lowercase letters, digits, `_` and `-`.
  static final RegExp kFolderSafe = RegExp(r'^[a-z0-9_-]+$');

  /// `dart create` / `flutter create` accept package names only.
  static final RegExp kDartPackageName = RegExp(r'^[a-z_][a-z0-9_]*$');

  /// The folder every project and every anchor lives DIRECTLY under.
  static String get workspaceRoot => _normalizePath(kAiProjectsFolderPath);

  /// Problems that block [create]; empty = the draft is good. Checks the
  /// name, the anchor folder (missing or empty), the rows (≥ 1, distinct,
  /// folder-safe, not the anchor name) and the existence rules of
  /// assumption a10 (existing rows exist, new rows do not).
  static List<String> validate(WorkspaceDraft d) {
    final out = <String>[];
    final root = workspaceRoot;
    final name = d.name.trim();

    if (name.isEmpty) {
      out.add('Workspace name is empty.');
    } else if (!kFolderSafe.hasMatch(name)) {
      out.add('Workspace name "$name" must use lowercase letters, digits, "_" or "-" only.');
    } else if (name == kPlanningMetaDir) {
      out.add('Workspace name "$name" is reserved for the meta store.');
    } else {
      final anchor = Directory('$root/$name');
      try {
        if (anchor.existsSync() && anchor.listSync(followLinks: false).isNotEmpty) {
          out.add('Anchor folder ${anchor.path} exists and is not empty - pick another name or empty it.');
          out.add('Anchor folder ${anchor.path} exists and is not empty - this workspace already exists: '
              'open it from the Workspaces list instead of creating it again, or pick another name.');
        }
      } catch (e) {
        out.add('Anchor folder ${anchor.path} cannot be inspected: $e');
      }
    }

    if (d.projects.isEmpty) out.add('Add at least one project row.');

    final seen = <String>{};
    for (final p in d.projects) {
      final folder = p.folder.trim();
      if (folder.isEmpty) {
        out.add('A project row has no folder name.');
        continue;
      }

      final safe = kFolderSafe.hasMatch(folder);
      if (!safe) out.add('Project folder "$folder" must use lowercase letters, digits, "_" or "-" only.');
      if (name.isNotEmpty && folder == name) {
        out.add('Project folder "$folder" equals the workspace name - the anchor must not reference itself.');
      }
      if (folder == kPlanningMetaDir) out.add('Project folder "$folder" is reserved for the meta store.');
      if (!seen.add(folder.toLowerCase())) out.add('Project folder "$folder" is listed twice.');

      final isDart = p.kind == ProjectKind.dartShelfApi || p.kind == ProjectKind.flutterApp;
      if (safe && isDart && !p.isExisting && !kDartPackageName.hasMatch(folder)) {
        out.add(
            'Project folder "$folder" (${p.kind.label}) must be a valid Dart package name for the scaffold command: lowercase letters, digits and "_", not starting with a digit.');
      }

      if (!safe) continue;
      final path = '$root/$folder';
      bool exists;
      try {
        exists = Directory(path).existsSync();
      } catch (_) {
        exists = false;
      }
      if (p.isExisting && !exists) {
        out.add(
            'Existing project "$folder" was not found at $path - it must live directly under the workspace root.');
      }
      if (!p.isExisting && exists) {
        out.add('New project "$folder" already exists at $path - mark it existing or choose another folder.');
      }
    }

    return out;
  }

  /// [p] with gate, scopes, read-only names and extensions filled from the
  /// recipe of its kind wherever the draft left them empty; [detectedKind]
  /// (ManifestReader) replaces an `other` kind of an existing project.
  static WorkspaceProject withRecipeDefaults(WorkspaceProject p, {ProjectKind? detectedKind}) {
    final kind = detectedKind ?? p.kind;
    final folder = v2NormRel(p.folder.trim());
    final r = ProjectRecipe.forKind(kind, folder);
    return p.copyWith(
      folder: folder,
      kind: kind,
      gateCommand: p.gateCommand.trim().isEmpty ? r.gateCommand : p.gateCommand.trim(),
      writableScopes: p.writableScopes.isEmpty ? r.writableScopes : p.writableScopes,
      readOnlyFileNames: p.readOnlyFileNames.isEmpty ? r.readOnlyFileNames : p.readOnlyFileNames,
      allowedExtensions: p.allowedExtensions.isEmpty ? r.allowedExtensions : p.allowedExtensions,
    );
  }

  /// Validates (a [StateError] with the joined problems), fills the recipe
  /// defaults (existing `other` rows get their kind from the manifest),
  /// writes anchor config + gates, saves `workspace.json` and adds the
  /// bootstrap tasks (project order, then [WorkspaceDraft.extraTasks]) to
  /// the workspace's blocker list. Returns the saved workspace.
  static Future<Workspace> create(WorkspaceDraft d) async {
    final problems = validate(d);
    if (problems.isNotEmpty) {
      throw StateError('Cannot create workspace:\n${problems.map((p) => '- $p').join('\n')}');
    }

    final root = workspaceRoot;
    final projects = <WorkspaceProject>[];
    for (final p in d.projects) {
      ProjectKind? detected;
      if (p.isExisting && p.kind == ProjectKind.other) {
        detected = (await ManifestReader.read('$root/${p.folder.trim()}')).kind;
      }
      projects.add(withRecipeDefaults(p, detectedKind: detected));
    }

    final ws = Workspace.create(
      name: d.name.trim(),
      workspaceRoot: root,
      projects: projects,
      intentSeed: d.intentSeed,
      coreRisk: d.coreRisk,
      blueprintSource: d.blueprintSource,
    );

    await ShaperConfigWriter.writeAnchor(ws);
    await ShaperConfigWriter.writeGates(ws);
    await WorkspaceStore.instance.save(ws);

    final tasks = <BlockerTask>[];
    for (final p in ws.projects) {
      final recipe = ProjectRecipe.forKind(p.kind, p.folder, gateCommand: p.gateCommand);
      tasks.addAll(ProjectRecipe.toBlockerTasks(
        recipe,
        workspaceRoot: root,
        projectName: p.folder,
        isExisting: p.isExisting,
        commandOverrides: d.commandOverrides,
      ));
    }
    tasks.addAll(d.extraTasks);
    await BlockerStore.instance.add(ws.anchorRoot, tasks);

    return ws;
  }

  /// Why the workspace at [anchorRoot] is not ready to open: open bootstrap
  /// tasks, missing project folders, a missing anchor config and the message
  /// of the v1 config resolver when it throws. Empty = Open workspace is safe.
  static Future<List<String>> bootstrapProblems(String anchorRoot) async {
    final anchor = _normalizePath(anchorRoot);
    final out = <String>[];

    final open = (await BlockerStore.instance.load(anchor))
        .where((t) => t.origin == BlockerOrigin.bootstrap && t.isOpen)
        .toList(growable: false);
    if (open.isNotEmpty) {
      final titles = open
          .map((t) => t.projectName.trim().isEmpty ? t.title : '${t.projectName.trim()}: ${t.title}')
          .join(', ');
      out.add('${open.length} bootstrap task(s) still open: $titles.');
    }

    final ws = await WorkspaceStore.instance.load(anchor);
    if (ws == null) {
      out.add('No workspace.json found for $anchor.');
    } else {
      for (final p in ws.projects) {
        final path = ws.projectRootFor(p.folder);
        if (!await Directory(path).exists()) {
          out.add('Project folder $path does not exist yet - run the bootstrap tasks.');
        }
      }
    }

    final configFile = File('$anchor/${ShaperConfigWriter.configFileName}');
    if (!await configFile.exists()) {
      out.add('Anchor config ${configFile.path} is missing.');
      return out;
    }

    try {
      await ProjectConfigProvider.resolveActiveConfigSnapshot(anchor);
    } catch (e) {
      out.add('Anchor config does not resolve: $e');
    }

    return out;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
