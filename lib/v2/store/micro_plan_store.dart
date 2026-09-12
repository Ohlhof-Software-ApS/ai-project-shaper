import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/surface_map.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2: persistence for the MicroPlan sidecar and the surface
/// cache in the workspace meta store.
///
///   <meta>/<project>/workplan_<id>/micro/microplan.json            the sidecar
///   <meta>/<project>/workplan_<id>/micro/wp_03_verify_1.json       one verify result
///   <meta>/<project>/workplan_<id>/micro/v2_calls.jsonl            per-call log (written by the v2 service)
///   <meta>/<project>/v2_surface_cache.json                         surface entries by path
///
/// [activeNotifier] follows WorkPlanStore.activePlanNotifier and carries the
/// sidecar of the active plan (null when the active plan has none / is none).
class MicroPlanStore {
  MicroPlanStore._() {
    WorkPlanStore.instance.activePlanNotifier.addListener(_onActivePlanChanged);
    _onActivePlanChanged();
  }

  static final MicroPlanStore instance = MicroPlanStore._();

  static const String surfaceCacheFile = 'v2_surface_cache.json';
  static const int surfaceCacheCap = 5000;

  static String microDirRel(String planId) => '${WorkPlanStore.workPlanDirRel(planId)}/micro';

  static String microPlanFileRel(String planId) => '${microDirRel(planId)}/microplan.json';

  static String verifyFileRel(String planId, int wpIndex, int attempt) =>
      '${microDirRel(planId)}/wp_${wpIndex.toString().padLeft(2, '0')}_verify_$attempt.json';

  static String callLogFileRel(String planId) => '${microDirRel(planId)}/v2_calls.jsonl';

  final ValueNotifier<MicroPlan?> activeNotifier = ValueNotifier<MicroPlan?>(null);

  int _loadSeq = 0;

  MicroPlan? get active => activeNotifier.value;

  String absPathFor(String projectRoot, String relPathInsideMeta) =>
      WorkPlanStore.instance.absPathFor(projectRoot, relPathInsideMeta);

  // ---------------------------------------------------------------------
  // Sidecar
  // ---------------------------------------------------------------------

  Future<MicroPlan> save(MicroPlan plan) async {
    await MetaStore.writeMetaFile(
      plan.projectRoot,
      microPlanFileRel(plan.workPlanId),
      '${plan.toPrettyJson()}\n',
    );

    final activePlan = WorkPlanStore.instance.activePlan;
    if (activePlan != null && activePlan.id == plan.workPlanId) {
      activeNotifier.value = plan;
    }

    return plan;
  }

  /// Null when the plan has no sidecar (or it is unreadable).
  Future<MicroPlan?> load(String projectRoot, String workPlanId) async {
    final file = File(absPathFor(projectRoot, microPlanFileRel(workPlanId)));
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return MicroPlan.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<bool> exists(String projectRoot, String workPlanId) =>
      File(absPathFor(projectRoot, microPlanFileRel(workPlanId))).exists();

  /// Persists one verify result next to the sidecar (readable per attempt).
  Future<void> saveVerify(String projectRoot, String workPlanId, int wpIndex, WpVerifyResult r) async {
    await MetaStore.writeMetaFile(
      projectRoot,
      verifyFileRel(workPlanId, wpIndex, r.attempt),
      const JsonEncoder.withIndent('  ').convert(r.toJson()),
    );
  }

  /// Re-reads the active plan's sidecar from disk.
  Future<MicroPlan?> refreshActive() async {
    final plan = WorkPlanStore.instance.activePlan;
    if (plan == null) {
      activeNotifier.value = null;
      return null;
    }
    final seq = ++_loadSeq;
    final mp = await load(plan.projectRoot, plan.id);
    if (seq != _loadSeq) return mp;
    activeNotifier.value = mp;
    return mp;
  }

  void _onActivePlanChanged() {
    final plan = WorkPlanStore.instance.activePlan;
    if (plan == null) {
      _loadSeq++;
      activeNotifier.value = null;
      return;
    }

    final current = activeNotifier.value;
    if (current != null && current.workPlanId != plan.id) activeNotifier.value = null;

    final seq = ++_loadSeq;
    load(plan.projectRoot, plan.id).then((mp) {
      if (seq != _loadSeq) return;
      activeNotifier.value = mp;
    }).catchError((Object e) {
      print('MicroPlanStore: failed to load sidecar of ${plan.id}: $e');
    });
  }

  // ---------------------------------------------------------------------
  // Surface cache
  // ---------------------------------------------------------------------

  /// Path → entry, in insertion order (oldest first). Empty when missing.
  Future<Map<String, SurfaceEntry>> loadSurfaceCache(String projectRoot) async {
    final out = <String, SurfaceEntry>{};
    final file = File(absPathFor(projectRoot, surfaceCacheFile));
    try {
      if (!await file.exists()) return out;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return out;
      final entries = decoded['entries'];
      if (entries is! Map) return out;
      entries.forEach((k, v) {
        if (v is! Map) return;
        final e = SurfaceEntry.fromJson(Map<String, dynamic>.from(v));
        if (e.path.isEmpty || e.contentHash.isEmpty) return;
        out[k.toString()] = e;
      });
    } catch (_) {
      // A broken cache is simply rebuilt.
    }
    return out;
  }

  /// Writes the cache, capped at [surfaceCacheCap] entries (oldest by
  /// insertion order dropped first).
  Future<void> saveSurfaceCache(String projectRoot, Map<String, SurfaceEntry> cache) async {
    final keys = cache.keys.toList();
    final start = keys.length > surfaceCacheCap ? keys.length - surfaceCacheCap : 0;

    final entries = <String, dynamic>{};
    for (var i = start; i < keys.length; i++) {
      final e = cache[keys[i]];
      if (e == null) continue;
      entries[keys[i]] = e.toJson();
    }

    final payload = <String, dynamic>{
      'version': 1,
      'savedAt': DateTime.now().toIso8601String(),
      'entries': entries,
    };

    try {
      await MetaStore.writeMetaFile(projectRoot, surfaceCacheFile, jsonEncode(payload));
    } catch (e) {
      print('MicroPlanStore: surface cache write failed: $e');
    }
  }
}
