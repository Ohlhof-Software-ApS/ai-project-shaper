import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2.1: persistence for the blocker tasks of one workspace
/// (assumption a7 — one list, one sheet, no sidecar churn):
///
///   <meta>/<anchor>/blockers.json    `{version: 1, tasks: [...]}`
///
/// [root] is always the ANCHOR root (meta-store key = its basename). Reads
/// never throw (a missing or broken file is an empty list). [tasksNotifier]
/// carries the list of the tracked root ([track]); every save/add/update/
/// remove of that root refreshes it.
class BlockerStore {
  BlockerStore._();

  static final BlockerStore instance = BlockerStore._();

  static const String fileRel = 'blockers.json';
  static const int version = 1;

  final ValueNotifier<List<BlockerTask>> tasksNotifier =
      ValueNotifier<List<BlockerTask>>(const <BlockerTask>[]);

  String? _trackedRoot;

  String? get trackedRoot => _trackedRoot;

  /// Open (open | failed) tasks of the tracked root.
  int get openCount => tasksNotifier.value.where((t) => t.isOpen).length;

  String absPathFor(String root) => WorkPlanStore.instance.absPathFor(root, fileRel);

  // ---------------------------------------------------------------------
  // Read
  // ---------------------------------------------------------------------

  /// All tasks of [root]; never throws.
  Future<List<BlockerTask>> load(String root) async {
    try {
      final file = File(absPathFor(root));
      if (!await file.exists()) return <BlockerTask>[];
      final decoded = jsonDecode(await file.readAsString());
      return parsePayload(decoded);
    } catch (_) {
      return <BlockerTask>[];
    }
  }

  /// `{version, tasks: [...]}` or a bare list → tasks (growable).
  static List<BlockerTask> parsePayload(dynamic decoded) {
    final raw = decoded is Map ? decoded['tasks'] : decoded;
    if (raw is! List) return <BlockerTask>[];
    final out = <BlockerTask>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final t = BlockerTask.fromJson(Map<String, dynamic>.from(item));
      if (t.title.isEmpty && t.command.isEmpty && t.seedFiles.isEmpty) continue;
      if (!seen.add(t.id)) continue;
      out.add(t);
    }
    return out;
  }

  /// Open | failed tasks of [root]. With [planId]: tasks of that plan PLUS
  /// tasks without a plan (bootstrap/blueprint/manual always block).
  Future<List<BlockerTask>> open(String root, {String? planId}) async {
    return openOf(await load(root), planId: planId);
  }

  /// Same filter as [open] over an in-memory list.
  static List<BlockerTask> openOf(List<BlockerTask> tasks, {String? planId}) {
    final pid = (planId ?? '').trim();
    return tasks
        .where((t) => t.isOpen && (pid.isEmpty || t.planId == null || t.planId == pid))
        .toList(growable: false);
  }

  Future<BlockerTask?> byId(String root, String id) async {
    for (final t in await load(root)) {
      if (t.id == id) return t;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Write
  // ---------------------------------------------------------------------

  /// Replaces the whole list.
  Future<List<BlockerTask>> save(String root, List<BlockerTask> tasks) async {
    final list = List<BlockerTask>.unmodifiable(tasks);
    final payload = <String, dynamic>{
      'version': version,
      'savedAt': DateTime.now().toIso8601String(),
      'tasks': list.map((t) => t.toJson()).toList(growable: false),
    };
    await MetaStore.writeMetaFile(root, fileRel, '${v2Pretty.convert(payload)}\n');
    _refresh(root, list);
    return list;
  }

  /// Appends [tasks]. A new OPEN command task is skipped when an open task
  /// with identical cwd + command already exists; known ids are skipped too.
  /// Returns the stored list.
  Future<List<BlockerTask>> add(String root, List<BlockerTask> tasks) async {
    final out = List<BlockerTask>.from(await load(root));
    final ids = out.map((t) => t.id).toSet();

    for (final t in tasks) {
      if (ids.contains(t.id)) continue;
      if (t.kind == BlockerKind.command && t.isOpen) {
        final dup = out.any((e) => e.kind == BlockerKind.command && e.isOpen && e.dedupeKey == t.dedupeKey);
        if (dup) continue;
      }
      out.add(t);
      ids.add(t.id);
    }

    return save(root, out);
  }

  /// Replaces the task with the same id (appended when unknown).
  Future<List<BlockerTask>> update(String root, BlockerTask task) async {
    final out = List<BlockerTask>.from(await load(root));
    final idx = out.indexWhere((t) => t.id == task.id);
    if (idx == -1) {
      out.add(task);
    } else {
      out[idx] = task;
    }
    return save(root, out);
  }

  Future<List<BlockerTask>> remove(String root, String id) async {
    final out = List<BlockerTask>.from(await load(root))..removeWhere((t) => t.id == id);
    return save(root, out);
  }

  // ---------------------------------------------------------------------
  // Tracking
  // ---------------------------------------------------------------------

  /// Loads [root] into [tasksNotifier] and follows it from now on.
  Future<void> track(String root) async {
    _trackedRoot = _normalizePath(root);
    tasksNotifier.value = List<BlockerTask>.unmodifiable(await load(root));
  }

  /// Re-reads the tracked root; no-op when none is tracked.
  Future<void> refresh() async {
    final root = _trackedRoot;
    if (root == null) return;
    tasksNotifier.value = List<BlockerTask>.unmodifiable(await load(root));
  }

  void untrack() {
    _trackedRoot = null;
    tasksNotifier.value = const <BlockerTask>[];
  }

  void _refresh(String root, List<BlockerTask> list) {
    final tracked = _trackedRoot;
    if (tracked == null || tracked != _normalizePath(root)) return;
    tasksNotifier.value = list;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
