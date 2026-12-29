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

  /// Every workspace the meta store knows (`<meta>/*/workspace.json`),
  /// newest `updatedAt` first; unreadable files are skipped, never throws.
  Future<List<Workspace>> listAll() async {
    final out = <Workspace>[];
    try {
      final root = Directory(MetaStore.workspaceMetaRoot());
      if (!await root.exists()) return out;
      await for (final e in root.list(recursive: false, followLinks: false)) {
        if (e is! Directory) continue;
        final file = File('${e.path}/$fileRel');
        try {
          if (!await file.exists()) continue;
          final decoded = jsonDecode(await file.readAsString());
          if (decoded is! Map) continue;
          final ws = Workspace.fromJson(Map<String, dynamic>.from(decoded));
          if (ws.name.isNotEmpty) out.add(ws);
        } catch (_) {
          // One broken workspace.json must not hide the others.
        }
      }
    } catch (_) {}
    out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return out;
  }

  /// Removes the registry entry (`workspace.json`) and the anchor folder when
  /// it holds nothing but shaper configs and summary.md. Project folders,
  /// plans and blockers stay untouched. Returns true when the anchor folder
  /// was removed too.
  Future<bool> forget(String anchorRoot) async {
    final file = File(absPathFor(anchorRoot));
    if (await file.exists()) await file.delete();

    final dir = Directory(anchorRoot);
    if (!await dir.exists()) return false;
    final entries = await dir.list(recursive: false, followLinks: false).toList();
    final onlyConfig = entries.every((e) => e is File && _isAnchorOnlyFile(_basename(e.path)));
    if (!onlyConfig) return false;
    await dir.delete(recursive: true);
    return true;
  }

  static bool _isAnchorOnlyFile(String name) =>
      name == 'summary.md' || (name.startsWith('.ai_shaper') && name.endsWith('.json'));

  static String _basename(String path) {
    final p = path.replaceAll('\\', '/');
    final idx = p.lastIndexOf('/');
    return idx == -1 ? p : p.substring(idx + 1);
  }
}
