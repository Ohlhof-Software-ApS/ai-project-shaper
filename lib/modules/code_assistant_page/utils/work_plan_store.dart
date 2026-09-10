import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:flutter/foundation.dart';

/// Shaper 2.0 / WP2: persistence for work plans in the workspace meta store.
///
///   <meta>/<project>/workplan_<id>/workplan.json       the artifact
///   <meta>/<project>/workplan_<id>/wp_03_output.json   execution output (written by WpExecutionResult)
///   <meta>/<project>/workplan_<id>/review_<ts>.json    review output (written by PlanReviewResult)
///   <meta>/<project>/active_workplan.json              pointer to the active plan
///
/// [activePlanNotifier] carries the active plan of the currently tracked
/// project so the build panel reappears on project switch / restart.
class WorkPlanStore {
  WorkPlanStore._();

  static final WorkPlanStore instance = WorkPlanStore._();

  static const String activePointerFile = 'active_workplan.json';

  static String workPlanDirRel(String planId) => 'workplan_$planId';

  static String workPlanFileRel(String planId) => '${workPlanDirRel(planId)}/workplan.json';

  static String wpOutputFileName(int index) => 'wp_${index.toString().padLeft(2, '0')}_output.json';

  static String wpOutputFileRel(String planId, int index) =>
      '${workPlanDirRel(planId)}/${wpOutputFileName(index)}';

  static String wpSummaryFileRel(String planId, int index) =>
      '${workPlanDirRel(planId)}/wp_${index.toString().padLeft(2, '0')}_summary.md';

  static String reviewFileRel(String planId, String ts, {String ext = 'json'}) =>
      '${workPlanDirRel(planId)}/review_$ts.$ext';

  final ValueNotifier<WorkPlan?> activePlanNotifier = ValueNotifier<WorkPlan?>(null);

  String? _trackedProjectRoot;

  String? get trackedProjectRoot => _trackedProjectRoot;

  WorkPlan? get activePlan => activePlanNotifier.value;

  String metaRootFor(String projectRoot) => MetaStore.metaRootFor(projectRoot);

  String absPathFor(String projectRoot, String relPathInsideMeta) {
    final rel = MetaStore.sanitizeMetaRelativePath(relPathInsideMeta);
    return '${metaRootFor(projectRoot)}/$rel';
  }

  // ---------------------------------------------------------------------
  // Plans
  // ---------------------------------------------------------------------

  Future<WorkPlan> save(WorkPlan plan) async {
    await MetaStore.writeMetaFile(
      plan.projectRoot,
      workPlanFileRel(plan.id),
      '${plan.toPrettyJson()}\n',
    );

    final active = activePlanNotifier.value;
    if (active != null && active.id == plan.id && _samePath(_trackedProjectRoot, plan.projectRoot)) {
      activePlanNotifier.value = plan;
    }

    return plan;
  }

  Future<WorkPlan?> load(String projectRoot, String planId) async {
    final file = File(absPathFor(projectRoot, workPlanFileRel(planId)));
    return _readPlan(file);
  }

  Future<List<WorkPlan>> list(String projectRoot) async {
    final out = <WorkPlan>[];
    final dir = Directory(metaRootFor(projectRoot));

    try {
      if (!await dir.exists()) return out;

      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is! Directory) continue;
        final name = _basename(entity.path);
        if (!name.startsWith('workplan_')) continue;

        final plan = await _readPlan(File('${entity.path}/workplan.json'));
        if (plan != null) out.add(plan);
      }
    } catch (_) {
      // Best-effort listing.
    }

    out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return out;
  }

  Future<void> delete(String projectRoot, String planId) async {
    final dir = Directory(absPathFor(projectRoot, workPlanDirRel(planId)));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }

    if (activePlanNotifier.value?.id == planId) {
      await setActive(projectRoot, null);
    }
  }

  // ---------------------------------------------------------------------
  // Active pointer
  // ---------------------------------------------------------------------

  /// Sets (or clears with null) the active plan of [projectRoot].
  Future<WorkPlan?> setActive(String projectRoot, String? planId) async {
    _trackedProjectRoot = _normalizePath(projectRoot);

    final payload = <String, dynamic>{
      'activeWorkPlanId': planId,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    await MetaStore.writeMetaFile(
      projectRoot,
      activePointerFile,
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
    );

    final plan = planId == null ? null : await load(projectRoot, planId);
    activePlanNotifier.value = plan;
    return plan;
  }

  /// Loads the active plan for [projectRoot] (called on project switch and at
  /// startup). Returns null and clears the notifier when none is active.
  Future<WorkPlan?> loadActive(String projectRoot) async {
    _trackedProjectRoot = _normalizePath(projectRoot);

    final file = File(absPathFor(projectRoot, activePointerFile));
    String? id;

    try {
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          final raw = (decoded['activeWorkPlanId'] ?? '').toString().trim();
          if (raw.isNotEmpty) id = raw;
        }
      }
    } catch (_) {
      id = null;
    }

    final plan = id == null ? null : await load(projectRoot, id);
    activePlanNotifier.value = plan;
    return plan;
  }

  /// Re-reads the active plan from disk (e.g. after an external edit).
  Future<WorkPlan?> refreshActive() async {
    final root = _trackedProjectRoot;
    if (root == null) return null;
    return loadActive(root);
  }

  // ---------------------------------------------------------------------
  // Stage outputs (readers; results persist the files)
  // ---------------------------------------------------------------------

  Future<WpExecutionOutput?> readWpOutput(String projectRoot, String planId, int index) async {
    final file = File(absPathFor(projectRoot, wpOutputFileRel(planId, index)));
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return WpExecutionOutput.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<List<PlanReviewOutput>> listReviews(String projectRoot, String planId) async {
    final out = <PlanReviewOutput>[];
    final dir = Directory(absPathFor(projectRoot, workPlanDirRel(planId)));

    try {
      if (!await dir.exists()) return out;

      final files = <File>[];
      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (name.startsWith('review_') && name.endsWith('.json')) files.add(entity);
      }

      files.sort((a, b) => a.path.compareTo(b.path));

      for (final f in files) {
        try {
          final decoded = jsonDecode(await f.readAsString());
          if (decoded is Map) out.add(PlanReviewOutput.fromJson(Map<String, dynamic>.from(decoded)));
        } catch (_) {}
      }
    } catch (_) {}

    return out;
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  Future<WorkPlan?> _readPlan(File file) async {
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return WorkPlan.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  static bool _samePath(String? a, String? b) {
    if (a == null || b == null) return false;
    return _normalizePath(a) == _normalizePath(b);
  }

  static String _basename(String path) {
    final norm = path.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
