import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/context/surface_extractor.dart';
import 'package:ai_project_shaper/v2/log/micro_call_log.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/surface_map.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';

/// Micro Shaper v2: the plumbing every v2 service shares — the guard
/// exception, the run phases, the build context (snapshot + surface map +
/// context sections) and the one routed stage call with retry + call log.
///
/// Lives in its own file so the WP runner and the review service can use it
/// without importing the orchestrating service (no import cycle).
class MicroPlanServiceException implements Exception {
  final String message;
  const MicroPlanServiceException(this.message);

  @override
  String toString() => message;
}

/// The phases of a v2 run as shown by the Micro Shaper page. `checkpoint`
/// and `blocked` are the two pauses: the spec awaits acceptance, or open
/// blocker tasks (v2.1) await the human before the run continues.
enum MicroRunPhase {
  idle,
  spec,
  checkpoint,
  blocked,
  planning,
  executing,
  gating,
  verifying,
  fixing,
  applying,
  reviewing,
  done,
}

/// One progress update of a v2 run (phase, message, current WP/attempt).
class MicroRunProgress {
  final String planId;
  final MicroRunPhase phase;
  final String message;
  final int? wpIndex;
  final int? attempt;

  const MicroRunProgress({
    required this.planId,
    required this.phase,
    this.message = '',
    this.wpIndex,
    this.attempt,
  });

  /// The run waits for the human: at the spec checkpoint or on open blockers.
  bool get isPaused => phase == MicroRunPhase.checkpoint || phase == MicroRunPhase.blocked;

  /// A run is in flight (not idle, not done, not paused).
  bool get isActive =>
      phase != MicroRunPhase.idle &&
      phase != MicroRunPhase.done &&
      phase != MicroRunPhase.checkpoint &&
      phase != MicroRunPhase.blocked;

  /// `executing · WP 3 · attempt 2 — message`
  String get label {
    final sb = StringBuffer(phase.name);
    if (wpIndex != null) sb.write(' · WP $wpIndex');
    if (attempt != null && attempt! > 1) sb.write(' · attempt $attempt');
    if (message.trim().isNotEmpty) sb.write(' — ${message.trim()}');
    return sb.toString();
  }
}

/// The build context of one v2 run: config snapshot, the scoped files
/// (refreshed from disk after every apply), their surface map (cached by
/// content hash in the meta store), the scope-policy + asset-list context
/// sections and the additional AI instructions of the anchor project.
class MicroRunContext {
  MicroRunContext._({
    required this.rootPath,
    required this.snapshot,
    required this.sections,
    required this.additionalInstructions,
    required this.surfaceCache,
    required this.files,
    required this.map,
  });

  final String rootPath;
  final ProjectConfigSnapshot snapshot;
  final List<String> sections;
  final String additionalInstructions;
  final Map<String, SurfaceEntry> surfaceCache;

  /// The scoped snapshot as it is right now (mutated by [refreshPaths]).
  List<ProjectFile> files;

  /// The surface map of [files] (rebuilt by [refreshPaths]).
  SurfaceMap map;

  /// Resolves the active config (fail-loud: writable scope required), builds
  /// the snapshot, the context sections and the surface map (persisted cache
  /// loaded and saved back).
  static Future<MicroRunContext> build(String rootPath) async {
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
    ScopePolicyContext.requireWritableScope(snapshot);

    final files = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
      rootPath: rootPath,
      scopeFolderPaths: snapshot.activeFolderAbsPaths,
      snapshot: snapshot,
    );

    final sections = <String>[];
    final scopeSection = ScopePolicyContext.buildSection(snapshot);
    if (scopeSection.trim().isNotEmpty) sections.add(scopeSection);
    final assets = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);
    if (assets.trim().isNotEmpty) sections.add('### AVAILABLE ASSET LIST ### \n\n $assets');

    final store = MicroPlanStore.instance;
    final cache = await store.loadSurfaceCache(rootPath);
    final map = SurfaceExtractor.buildMap(files, cache: cache);
    await store.saveSurfaceCache(rootPath, cache);

    final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
      rootPath,
      scopeFolderPath: snapshot.activeFolderAbsPaths.isEmpty ? null : snapshot.activeFolderAbsPaths.first,
      snapshot: snapshot,
    );

    return MicroRunContext._(
      rootPath: rootPath,
      snapshot: snapshot,
      sections: List.unmodifiable(sections),
      additionalInstructions: addIns,
      surfaceCache: cache,
      files: files,
      map: map,
    );
  }

  /// The root every snapshot path is relative to (normalized).
  String get effectiveRoot => _normalizePath(snapshot.effectiveRootPath);

  /// Distinct owner-project prefixes of the writable scopes: the first path
  /// segment in workspace mode, `''` (whole snapshot) otherwise.
  List<String> get ownerProjectPrefixes {
    if (!snapshot.isWorkspaceMode) return const <String>[''];
    final out = <String>{};
    for (final p in snapshot.writeFolderPolicies) {
      final rel = v2NormRel(p.folderRelPath);
      if (rel.isEmpty) continue;
      final idx = rel.indexOf('/');
      out.add(idx == -1 ? rel : rel.substring(0, idx));
    }
    final list = out.toList()..sort();
    return list.isEmpty ? const <String>[''] : list;
  }

  /// `writable scopes: web/src · read-only: ref/src` for one owner prefix.
  String projectRoleFor(String prefix) {
    final p = v2NormRel(prefix);
    bool inProject(String rel) {
      final r = v2NormRel(rel);
      if (p.isEmpty) return true;
      return r == p || r.startsWith('$p/');
    }

    final rw = snapshot.writeFolderPolicies
        .where((x) => inProject(x.folderRelPath))
        .map((x) => x.folderRelPath.isEmpty ? '.' : x.folderRelPath)
        .toList();
    final ro = snapshot.readOnlyFolderPolicies
        .where((x) => inProject(x.folderRelPath))
        .map((x) => x.folderRelPath.isEmpty ? '.' : x.folderRelPath)
        .toList();

    final sb = StringBuffer();
    if (rw.isNotEmpty) sb.write('writable scopes: ${rw.join(', ')}');
    if (ro.isNotEmpty) {
      if (sb.isNotEmpty) sb.write(' · ');
      sb.write('read-only: ${ro.join(', ')}');
    }
    return sb.toString();
  }

  /// Number of surface-map files a selection leaves as surface only.
  int surfaceFileCount(ContextSelection selection) {
    if (!selection.hasSurface) return 0;
    return map.paths.difference(selection.fullPaths.toSet()).length;
  }

  /// Re-reads [relPaths] from disk into [files] (removed when the file is
  /// gone) and rebuilds the surface map. Returns the paths actually refreshed.
  Future<List<String>> refreshPaths(Iterable<String> relPaths) async {
    final byPath = <String, ProjectFile>{for (final f in files) v2NormRel(f.filePath): f};
    final refreshed = <String>[];

    for (final raw in relPaths) {
      final rel = v2NormRel(raw);
      if (rel.isEmpty) continue;
      final abs = '$effectiveRoot/$rel';
      final file = File(abs);

      if (!await file.exists()) {
        if (byPath.remove(rel) != null) refreshed.add(rel);
        continue;
      }

      String content;
      try {
        content = await file.readAsString();
      } catch (_) {
        continue;
      }

      final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(content, abs);
      final policy = snapshot.matchingFolderPolicyForRelativePath(rel);
      final base = rel.split('/').last;
      byPath[rel] = ProjectFile(
        filePath: rel,
        content: cleaned,
        isReadOnly: base.startsWith('.') || (policy?.isReadOnly ?? false),
      );
      refreshed.add(rel);
    }

    files = byPath.values.toList()
      ..sort((a, b) => a.filePath.toLowerCase().compareTo(b.filePath.toLowerCase()));
    map = SurfaceExtractor.buildMap(files, cache: surfaceCache);
    return refreshed;
  }

  /// Persists the surface cache (best effort, never throws).
  Future<void> saveSurfaceCache() => MicroPlanStore.instance.saveSurfaceCache(rootPath, surfaceCache);

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}

/// One executed v2 stage call: the structured result, the log entry that
/// went into `v2_calls.jsonl` (and belongs on the sidecar via `logStage`),
/// retries and wall time.
class MicroStageRun {
  final V2Stage stage;
  final RouteTarget target;
  final StructuredCallResult result;
  final StageLogEntry entry;
  final int retries;
  final Duration duration;

  const MicroStageRun({
    required this.stage,
    required this.target,
    required this.result,
    required this.entry,
    required this.retries,
    required this.duration,
  });

  StructuredCallUsage get usage => result.usage;

  /// `gemini/gemini-3.8-flash · selected · 84.2k in / 12.1k out tokens · 71s · 1 retry`
  String get label {
    final sb = StringBuffer('${target.label} · ${usage.label} · ${duration.inSeconds}s');
    if (retries > 0) sb.write(' · $retries retr${retries == 1 ? 'y' : 'ies'}');
    return sb.toString();
  }
}

/// Executes one routed stage call for a plan: router → datasource →
/// [StructuredCallRetry] → call log line. The caller records `entry` on the
/// sidecar (`MicroPlan.logStage`) because the sidecar is immutable.
class MicroStageCaller {
  final String rootPath;
  final String planId;

  const MicroStageCaller({required this.rootPath, required this.planId});

  /// Runs [part] on the provider routed for [stage] with the files of
  /// [selection] in full and its surface section (plus the run's scope/asset
  /// sections) as context. [surfaceFilesOverride] is for callers that built
  /// the selection over a file set other than `ctx.files`.
  Future<MicroStageRun> call(
    V2Stage stage,
    StructuredCallPart part, {
    required String input,
    required ContextSelection selection,
    required MicroRunContext ctx,
    List<ContextImage>? contextImages,
    String? conversationHistoryJson,
    int? wpIndex,
    int? surfaceFilesOverride,
  }) async {
    final router = StageRouter.instance;
    await router.load();
    final target = router.targetFor(stage);
    final ds = router.dataSourceFor(
      stage,
      projectRoot: rootPath,
      additionalInstructions: ctx.additionalInstructions,
    );

    final sections = <String>[...ctx.sections, ...selection.contextSections];
    var retries = 0;
    final sw = Stopwatch()..start();

    final result = await StructuredCallRetry.run<StructuredCallResult>(
      () => ds.executeStructured(
        part,
        input: input,
        projectFiles: selection.projectFilesOrNull,
        contextSections: sections.isEmpty ? null : sections,
        contextImages: contextImages == null || contextImages.isEmpty ? null : contextImages,
        conversationHistoryJson: conversationHistoryJson,
      ),
      onRetry: (attempt, error, wait) {
        retries++;
        print('MicroShaper[${stage.key}]: attempt $attempt failed ($error) — retrying in ${wait.inSeconds}s');
      },
    );

    sw.stop();

    final entry = MicroCallLog.entry(
      stage: stage,
      target: target,
      wpIndex: wpIndex,
      usage: result.usage,
      fullFiles: selection.fullFiles.length,
      surfaceFiles: surfaceFilesOverride ?? ctx.surfaceFileCount(selection),
      duration: sw.elapsed,
      retries: retries,
    );
    await MicroCallLog.append(rootPath, planId, entry);

    return MicroStageRun(
      stage: stage,
      target: target,
      result: result,
      entry: entry,
      retries: retries,
      duration: sw.elapsed,
    );
  }
}
