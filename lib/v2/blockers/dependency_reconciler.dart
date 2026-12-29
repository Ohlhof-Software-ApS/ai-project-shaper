import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/workspace/manifest_reader.dart';

/// Micro Shaper v2.1: dependencies flow through commands, not manifests.
/// Declared [WpDependency]s (plan contracts, executor `newDependencies`) are
/// diffed against the read-only `pubspec.yaml` / `package.json` of their
/// project; every project with missing packages gets ONE
/// `dart pub add …` / `flutter pub add …` / `npm install …` blocker task
/// (a `manual` task when no recipe knows the project kind). [recheckDone]
/// re-reads the manifests after the human ran the commands and reopens tasks
/// whose packages are still missing.
class DependencyReconciler {
  DependencyReconciler._();

  /// Title of the plan-level dependency tasks.
  static const String kPlanTitle = 'Add packages for the plan';

  /// Title of the WP-level dependency tasks.
  static String wpTitle(int wpIndex) => 'Add packages for WP $wpIndex';

  /// The absolute project root a declared project folder resolves to:
  /// workspace mode → `<effectiveRoot>/<first segment of folder>`; an empty
  /// folder in workspace mode → the first writable owner root; single-project
  /// mode → the anchor project root regardless of the declared name.
  static String projectRootFor(String projectFolder, ProjectConfigSnapshot snapshot) {
    if (!snapshot.isWorkspaceMode) return _normalizePath(snapshot.projectRootPath);

    final folder = v2NormRel(projectFolder);
    if (folder.isEmpty) {
      final write = snapshot.writeFolderPolicies;
      if (write.isNotEmpty) return _normalizePath(write.first.ownerProjectRootPath);
      if (snapshot.folderPolicies.isNotEmpty) {
        return _normalizePath(snapshot.folderPolicies.first.ownerProjectRootPath);
      }
      return _normalizePath(snapshot.effectiveRootPath);
    }

    final idx = folder.indexOf('/');
    final first = idx == -1 ? folder : folder.substring(0, idx);
    return '${_normalizePath(snapshot.effectiveRootPath)}/$first';
  }

  /// Kind of the project at [projectRoot]: the workspace row's kind when it
  /// knows one (other than `other`), else what the manifest implies, else
  /// `other`.
  static Future<ProjectKind> kindFor(String projectRoot, Workspace? ws) async {
    final root = _normalizePath(projectRoot);
    final fromWs = ws?.projectByFolder(_basename(root))?.kind;
    if (fromWs != null && fromWs != ProjectKind.other) return fromWs;
    final fromManifest = (await ManifestReader.read(root)).kind;
    return fromManifest ?? fromWs ?? ProjectKind.other;
  }

  /// One blocker task per project root with missing packages: [deps] grouped
  /// by resolved root, packages already in the manifest (main or dev) dropped,
  /// the rest turned into the kind's add command. Kind `other` (no recipe)
  /// yields a `manual` task listing the packages instead. Sorted by root.
  static Future<List<BlockerTask>> forDependencies({
    required List<WpDependency> deps,
    required BlockerOrigin origin,
    String? planId,
    int? wpIndex,
    required ProjectConfigSnapshot snapshot,
    Workspace? ws,
    required String title,
  }) async {
    final byRoot = <String, List<WpDependency>>{};
    for (final d in deps) {
      if (d.package.trim().isEmpty) continue;
      final root = projectRootFor(d.project, snapshot);
      final list = byRoot.putIfAbsent(root, () => <WpDependency>[]);
      final idx = list.indexWhere((e) => e.package.toLowerCase() == d.package.toLowerCase());
      if (idx == -1) {
        list.add(d.copyWith(package: d.package.trim()));
        continue;
      }
      list[idx] = _merge(list[idx], d);
    }

    final roots = byRoot.keys.toList()..sort();
    final out = <BlockerTask>[];

    for (final root in roots) {
      final declared = byRoot[root]!;
      final installed = await ManifestReader.read(root);
      final missing = declared.where((d) => !installed.has(d.package)).toList(growable: false);
      if (missing.isEmpty) continue;

      final kind = await kindFor(root, ws);
      final main = missing.where((d) => !d.isDev).map((d) => d.package).toList(growable: false);
      final dev = missing.where((d) => d.isDev).map((d) => d.package).toList(growable: false);
      final name = _basename(root);
      final reasons = _joinReasons(missing);
      final command = kind == ProjectKind.other ? '' : ManifestReader.addCommand(kind, main, dev);

      if (command.isEmpty) {
        final list = <String>[...main, ...dev.map((p) => '$p (dev)')].join(', ');
        out.add(BlockerTask.create(
          origin: origin,
          kind: BlockerKind.manual,
          title: '$title — $name (manual)',
          planId: planId,
          wpIndex: wpIndex,
          projectName: name,
          projectRoot: root,
          cwd: root,
          reason: 'No install recipe for project kind "${kind.key}" — add these packages by hand: $list.'
              '${reasons.isEmpty ? '' : ' $reasons'}',
        ));
        continue;
      }

      out.add(BlockerTask.create(
        origin: origin,
        kind: BlockerKind.command,
        title: title,
        planId: planId,
        wpIndex: wpIndex,
        projectName: name,
        projectRoot: root,
        cwd: root,
        reason: reasons.isEmpty ? 'declared dependencies not in the manifest' : reasons,
        command: command,
      ));
    }

    return out;
  }

  /// Plan level: every contract's dependencies (deduped by key, reasons
  /// tagged with their WP) → tasks of origin `plan`.
  static Future<List<BlockerTask>> reconcilePlan(
    MicroPlan micro,
    ProjectConfigSnapshot snapshot,
    Workspace? ws,
  ) {
    final merged = <String, WpDependency>{};
    final keys = micro.contracts.keys.toList()..sort();

    for (final k in keys) {
      for (final d in micro.contracts[k]!.dependencies) {
        if (d.package.trim().isEmpty) continue;
        final tagged = d.copyWith(reason: _tag(k, d.reason));
        final key = d.key.toLowerCase();
        final prev = merged[key];
        merged[key] = prev == null ? tagged : _merge(prev, tagged);
      }
    }

    return forDependencies(
      deps: merged.values.toList(growable: false),
      origin: BlockerOrigin.plan,
      planId: micro.workPlanId,
      snapshot: snapshot,
      ws: ws,
      title: kPlanTitle,
    );
  }

  /// WP level: an executor's `newDependencies` → tasks of origin `wp`.
  static Future<List<BlockerTask>> reconcileWp(
    int wpIndex,
    List<WpDependency> newDeps,
    String planId,
    ProjectConfigSnapshot snapshot,
    Workspace? ws,
  ) {
    final tagged = newDeps
        .where((d) => d.package.trim().isNotEmpty)
        .map((d) => d.copyWith(reason: _tag(wpIndex, d.reason)))
        .toList(growable: false);

    return forDependencies(
      deps: tagged,
      origin: BlockerOrigin.wp,
      planId: planId,
      wpIndex: wpIndex,
      snapshot: snapshot,
      ws: ws,
      title: wpTitle(wpIndex),
    );
  }

  /// Re-reads the manifest of every `done` command task of origin plan | wp
  /// and reopens (and stores) those whose packages are still missing.
  /// Returns the re-opened tasks.
  static Future<List<BlockerTask>> recheckDone(String anchorRoot, ProjectConfigSnapshot snapshot) async {
    final store = BlockerStore.instance;
    final tasks = await store.load(anchorRoot);
    final reopened = <BlockerTask>[];

    for (final t in tasks) {
      if (t.status != BlockerStatus.done || t.kind != BlockerKind.command) continue;
      if (t.origin != BlockerOrigin.plan && t.origin != BlockerOrigin.wp) continue;

      final packages = packagesInCommand(t.command);
      if (packages.isEmpty) continue;

      var root = _normalizePath(t.cwd);
      if (root.isEmpty) root = _normalizePath(t.projectRoot);
      if (root.isEmpty) root = projectRootFor(t.projectName, snapshot);
      if (root.isEmpty) continue;

      final installed = await ManifestReader.read(root);
      final missing = packages.where((p) => !installed.has(p)).toList(growable: false);
      if (missing.isEmpty) continue;

      final note = missing.length == 1
          ? 'package ${missing.single} still missing after run'
          : 'packages ${missing.join(', ')} still missing after run';
      final r = t.reopen(note);
      await store.update(anchorRoot, r);
      reopened.add(r);
    }

    return reopened;
  }

  /// Package names of an add/install command: tokens after `add` / `install`
  /// in every `&&` segment, flags dropped, `dev:` and version suffixes
  /// stripped, deduped in order.
  static List<String> packagesInCommand(String command) {
    final out = <String>[];
    for (final seg in command.split('&&')) {
      final tokens = seg.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList(growable: false);
      final idx = tokens.indexWhere((t) => t == 'add' || t == 'install' || t == 'i');
      if (idx == -1) continue;
      for (final raw in tokens.skip(idx + 1)) {
        if (raw.startsWith('-')) continue;
        var t = raw;
        if (t.startsWith('dev:')) t = t.substring(4);
        t = stripVersion(t);
        if (t.isEmpty || out.contains(t)) continue;
        out.add(t);
      }
    }
    return out;
  }

  /// `postgres:^3.0` → `postgres`, `react@18` → `react`, `@scope/pkg@1` → `@scope/pkg`.
  static String stripVersion(String token) {
    var s = token.trim();
    final colon = s.indexOf(':');
    if (colon > 0) s = s.substring(0, colon);
    final at = s.indexOf('@', 1);
    if (at > 0) s = s.substring(0, at);
    return s.trim();
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  static String _tag(int wpIndex, String reason) {
    final r = reason.trim();
    return r.isEmpty ? 'needed by WP $wpIndex' : 'needed by WP $wpIndex: $r';
  }

  /// Same package declared twice: `main` beats `dev`, reasons are joined.
  static WpDependency _merge(WpDependency prev, WpDependency next) {
    final scope = prev.isDev && !next.isDev ? DependencyScope.main : prev.scope;
    final a = prev.reason.trim();
    final b = next.reason.trim();
    final reason = b.isEmpty || b == a ? a : (a.isEmpty ? b : '$a; $b');
    return prev.copyWith(scope: scope, reason: reason);
  }

  static String _joinReasons(List<WpDependency> deps) {
    final out = <String>[];
    for (final d in deps) {
      final r = d.reason.trim();
      if (r.isEmpty || out.contains(r)) continue;
      out.add(r);
    }
    return out.join('; ');
  }

  static String _basename(String path) {
    final p = _normalizePath(path);
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
