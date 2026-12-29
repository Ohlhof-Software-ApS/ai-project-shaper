import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/workspace/recipe_seeds.dart';

/// Micro Shaper v2.1: one step of a project recipe — a shell command or a set
/// of seed files — before it becomes a [BlockerTask] of a concrete project.
class RecipeStep {
  final BlockerKind kind;

  /// Stable title; the command override key of a project is `'<project>/<title>'`.
  final String title;
  final String reason;

  /// Shell command of a command step; '' for seed steps.
  final String command;

  /// Runs in the workspace root instead of the project folder (scaffolds).
  final bool cwdIsWorkspaceRoot;

  /// Seed steps: project-relative path → rendered file content.
  final Map<String, String> seedFiles;

  const RecipeStep({
    required this.kind,
    required this.title,
    this.reason = '',
    this.command = '',
    this.cwdIsWorkspaceRoot = false,
    this.seedFiles = const <String, String>{},
  });

  /// A command step.
  RecipeStep.command({
    required this.title,
    required String command,
    this.reason = '',
    this.cwdIsWorkspaceRoot = false,
  })  : kind = BlockerKind.command,
        command = command.trim(),
        seedFiles = const <String, String>{};

  /// A seed-files step (always runs in the project folder).
  RecipeStep.seeds({
    required this.title,
    required Map<String, String> seedFiles,
    this.reason = '',
  })  : kind = BlockerKind.seed,
        command = '',
        cwdIsWorkspaceRoot = false,
        seedFiles = Map.unmodifiable(seedFiles);

  bool get isCommand => kind == BlockerKind.command;

  /// The same step with another command (edited in the wizard).
  RecipeStep withCommand(String c) => RecipeStep(
        kind: kind,
        title: title,
        reason: reason,
        command: c.trim(),
        cwdIsWorkspaceRoot: cwdIsWorkspaceRoot,
        seedFiles: seedFiles,
      );
}

/// Micro Shaper v2.1: kind → scaffold command, post-install commands, house
/// seeds, git init, verify, scope policy and gate (assumptions a5 and a8).
/// Deterministic, no AI; every command is editable before it runs.
class ProjectRecipe {
  static const String kTitleScaffold = 'Scaffold project';
  static const String kTitleInstall = 'Install dependencies';
  static const String kTitleHouseDependencies = 'Add house dependencies';
  static const String kTitleSeeds = 'Write house seed files';
  static const String kTitleGitInit = 'Initialise git repository';
  static const String kTitleVerify = 'Verify: run the gate once';

  /// Organisation passed to `flutter create --org`.
  static const String kFlutterOrg = 'dk.ohlhof';

  final ProjectKind kind;
  final RecipeStep? scaffold;
  final List<RecipeStep> postInstall;
  final RecipeStep? seeds;
  final RecipeStep gitInit;
  final RecipeStep? verify;

  /// Project-relative writable scopes of the anchor config.
  final List<String> writableScopes;

  /// Names attached read-only (whole-project names-only entry).
  final List<String> readOnlyFileNames;
  final List<String> allowedExtensions;
  final String gateCommand;

  const ProjectRecipe({
    required this.kind,
    this.scaffold,
    this.postInstall = const <RecipeStep>[],
    this.seeds,
    required this.gitInit,
    this.verify,
    required this.writableScopes,
    required this.readOnlyFileNames,
    required this.allowedExtensions,
    required this.gateCommand,
  });

  /// The key of [toBlockerTasks]' `commandOverrides` for one step.
  static String overrideKey(String projectName, String stepTitle) => '${projectName.trim()}/$stepTitle';

  /// The recipe of [kind] for the project folder [name]. [gateCommand]
  /// overrides the house gate when non-empty (edited in the wizard).
  static ProjectRecipe forKind(ProjectKind kind, String name, {String? gateCommand}) {
    final n = name.trim();
    final gate = _gate(gateCommand, kind);

    switch (kind) {
      case ProjectKind.dartShelfApi:
        return ProjectRecipe(
          kind: kind,
          scaffold: RecipeStep.command(
            title: kTitleScaffold,
            reason:
                'Creates the shelf server project from the Dart SDK template (bin/server.dart, test/, pubspec.yaml).',
            command: 'dart create -t server-shelf $n',
            cwdIsWorkspaceRoot: true,
          ),
          postInstall: [
            RecipeStep.command(
              title: kTitleHouseDependencies,
              reason: 'The house env and DB seeds need dotenv (reads .env) and postgres (the DB_* connection).',
              command: 'dart pub add dotenv postgres',
            ),
          ],
          seeds: RecipeStep.seeds(
            title: kTitleSeeds,
            reason:
                'Environment layer of the API: .env.example, local Postgres compose, Dockerfile, first migration, .gitignore, empty lib/ so every scope folder exists.',
            seedFiles: RecipeSeeds.renderAll(RecipeSeeds.dartApiSeeds, n),
          ),
          gitInit: _git('dart shelf api'),
          verify: _verify(gate),
          writableScopes: const <String>['lib', 'bin', 'test', 'migrations'],
          readOnlyFileNames: const <String>['pubspec.yaml', 'Dockerfile', 'docker-compose.dev.yml', '.env.example'],
          allowedExtensions: const <String>['.dart', '.sql'],
          gateCommand: gate,
        );

      case ProjectKind.flutterApp:
        return ProjectRecipe(
          kind: kind,
          scaffold: RecipeStep.command(
            title: kTitleScaffold,
            reason: 'Creates the Flutter app (iOS + Android platforms only) with the house organisation.',
            command: 'flutter create --org $kFlutterOrg --platforms ios,android $n',
            cwdIsWorkspaceRoot: true,
          ),
          seeds: RecipeStep.seeds(
            title: kTitleSeeds,
            reason: 'Environment layer of the app: lib/config/env.dart with Env.apiBase from --dart-define.',
            seedFiles: RecipeSeeds.renderAll(RecipeSeeds.flutterSeeds, n),
          ),
          gitInit: _git('flutter app'),
          verify: _verify(gate),
          writableScopes: const <String>['lib', 'test'],
          readOnlyFileNames: const <String>['pubspec.yaml'],
          allowedExtensions: const <String>['.dart'],
          gateCommand: gate,
        );

      case ProjectKind.viteReactTs:
        return ProjectRecipe(
          kind: kind,
          scaffold: RecipeStep.command(
            title: kTitleScaffold,
            reason: 'Creates the Vite React TypeScript app (non-interactive template form).',
            command: 'npm create vite@latest $n -- --template react-ts',
            cwdIsWorkspaceRoot: true,
          ),
          postInstall: [
            RecipeStep.command(
              title: kTitleInstall,
              reason: 'Installs the template dependencies so the seeds overwrite existing files and the gate can run.',
              command: 'npm install',
            ),
            RecipeStep.command(
              title: kTitleHouseDependencies,
              reason: 'Tailwind v4 via the Vite plugin - the house styling layer.',
              command: 'npm install -D tailwindcss @tailwindcss/vite',
            ),
          ],
          seeds: RecipeStep.seeds(
            title: kTitleSeeds,
            reason:
                'Environment layer of the web app: vite.config.ts (port 5174, /api proxy), Tailwind entry css, the relative API client.',
            seedFiles: RecipeSeeds.renderAll(RecipeSeeds.viteSeeds, n),
          ),
          gitInit: _git('vite react ts'),
          verify: _verify(gate),
          writableScopes: const <String>['src'],
          readOnlyFileNames: const <String>[
            'package.json',
            'vite.config.ts',
            'tsconfig.json',
            'tsconfig.app.json',
            'index.html',
          ],
          allowedExtensions: const <String>['.ts', '.tsx', '.css'],
          gateCommand: gate,
        );

      case ProjectKind.other:
        return ProjectRecipe(
          kind: kind,
          scaffold: RecipeStep.command(
            title: kTitleScaffold,
            reason: 'No CLI scaffold for this kind - creates the folder and its src/ scope so the config resolves.',
            command: 'mkdir -p $n/src',
            cwdIsWorkspaceRoot: true,
          ),
          gitInit: RecipeStep.command(
            title: kTitleGitInit,
            reason: 'Every project is its own repository; the first commit marks the empty scaffold.',
            command: 'git init && git add -A && git commit --allow-empty -m "scaffold: project"',
          ),
          verify: _verify(gate),
          writableScopes: const <String>['src'],
          readOnlyFileNames: const <String>['package.json', 'pubspec.yaml'],
          allowedExtensions: const <String>['.dart', '.ts', '.tsx', '.css', '.sql', '.md'],
          gateCommand: gate,
        );
    }
  }

  /// The steps in run order: scaffold → post-install → seeds → git init →
  /// verify; existing projects (assumption a10) get the verify step only.
  List<RecipeStep> steps({required bool isExisting}) {
    if (isExisting) return verify == null ? const <RecipeStep>[] : <RecipeStep>[verify!];
    return <RecipeStep>[
      if (scaffold != null) scaffold!,
      ...postInstall,
      if (seeds != null) seeds!,
      gitInit,
      if (verify != null) verify!,
    ];
  }

  /// The bootstrap blocker tasks of one project, in run order. Scaffolds run
  /// in [workspaceRoot], everything else in `<workspaceRoot>/<projectName>`;
  /// [commandOverrides] (`'<project>/<step title>'` → command) replace the
  /// command of command steps.
  static List<BlockerTask> toBlockerTasks(
    ProjectRecipe r, {
    required String workspaceRoot,
    required String projectName,
    required bool isExisting,
    Map<String, String> commandOverrides = const <String, String>{},
  }) {
    final root = _normalizePath(workspaceRoot);
    final project = projectName.trim();
    final projectRoot = '$root/$project';
    final out = <BlockerTask>[];

    for (final step in r.steps(isExisting: isExisting)) {
      var command = step.command;
      if (step.isCommand) {
        final override = (commandOverrides[overrideKey(project, step.title)] ?? '').trim();
        if (override.isNotEmpty) command = override;
      }

      out.add(BlockerTask.create(
        origin: BlockerOrigin.bootstrap,
        kind: step.kind,
        title: step.title,
        projectName: project,
        projectRoot: projectRoot,
        cwd: step.cwdIsWorkspaceRoot ? root : projectRoot,
        reason: step.reason,
        command: command,
        seedFiles: step.seedFiles,
      ));
    }

    return out;
  }

  static String _gate(String? override, ProjectKind kind) {
    final o = (override ?? '').trim();
    return o.isNotEmpty ? o : kind.defaultGateCommand;
  }

  static RecipeStep _git(String label) => RecipeStep.command(
        title: kTitleGitInit,
        reason:
            'Every project is its own repository; the first commit is the scaffold, so every later diff is the model\'s work.',
        command: 'git init && git add -A && git commit -m "scaffold: $label"',
      );

  static RecipeStep? _verify(String gate) {
    final g = gate.trim();
    if (g.isEmpty) return null;
    return RecipeStep.command(
      title: kTitleVerify,
      reason: 'Runs the gate once so the first work package starts from green.',
      command: g,
    );
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
