import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';

/// Micro Shaper v2.1: persistence for the [Workspace] artifact in the
/// workspace meta store:
///
///   <meta>/<anchor>/workspace.json
///
/// Keyed by the ANCHOR root (basename = workspace name). Reads never throw.
class WorkspaceStore {
  WorkspaceStore._();

  static final WorkspaceStore instance = WorkspaceStore._();

  static const String fileRel = 'workspace.json';

  String absPathFor(String anchorRoot) => WorkPlanStore.instance.absPathFor(anchorRoot, fileRel);

  /// The workspace of [anchorRoot], null when none or unreadable.
  Future<Workspace?> load(String anchorRoot) async {
    try {
      final file = File(absPathFor(anchorRoot));
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      final ws = Workspace.fromJson(Map<String, dynamic>.from(decoded));
      return ws.name.isEmpty ? null : ws;
    } catch (_) {
      return null;
    }
  }

  /// Writes `workspace.json` under the meta root of [Workspace.anchorRoot].
  Future<Workspace> save(Workspace ws) async {
    await MetaStore.writeMetaFile(ws.anchorRoot, fileRel, '${ws.toPrettyJson()}\n');
    return ws;
  }

  Future<bool> exists(String anchorRoot) async {
    try {
      return await File(absPathFor(anchorRoot)).exists();
    } catch (_) {
      return false;
    }
  }
}
