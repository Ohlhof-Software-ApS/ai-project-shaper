import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_view_support.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';
import 'package:flutter/material.dart';

/// Micro Shaper v2.1: the Workspaces sheet — every workspace the meta store
/// knows (`<meta>/<anchor>/workspace.json`) with its projects, the open
/// blocker count and whether anchor and project folders still exist. Pick one
/// to open it, forget one (registry entry + config-only anchor folder; projects,
/// plans and blockers stay), or start the Create-workspace wizard.
class WorkspacePickerSheet extends StatefulWidget {
  const WorkspacePickerSheet({super.key, this.currentAnchorRoot, this.onCreate});

  /// Anchor root of the page that opened the sheet — marked `current`.
  final String? currentAnchorRoot;

  /// Called after the sheet closed when "Create workspace…" was chosen.
  final VoidCallback? onCreate;

  /// Opens the sheet; resolves with the picked workspace, null otherwise
  /// (also when "Create workspace…" was chosen — [onCreate] fires then).
  static Future<Workspace?> show(
    BuildContext context, {
    String? currentAnchorRoot,
    VoidCallback? onCreate,
  }) {
    return showModalBottomSheet<Workspace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: WorkspacePickerSheet(currentAnchorRoot: currentAnchorRoot, onCreate: onCreate),
      ),
    );
  }

  @override
  State<WorkspacePickerSheet> createState() => _WorkspacePickerSheetState();
}

/// One workspace plus the disk facts the list shows.
class _WorkspaceRow {
  final Workspace ws;
  final bool anchorExists;
  final List<String> missingProjects;
  final int openBlockers;

  const _WorkspaceRow({
    required this.ws,
    required this.anchorExists,
    required this.missingProjects,
    required this.openBlockers,
  });

  bool get isHealthy => anchorExists && missingProjects.isEmpty;
}

class _WorkspacePickerSheetState extends State<WorkspacePickerSheet> {
  List<_WorkspaceRow>? _rows;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await WorkspaceStore.instance.listAll();
    final rows = <_WorkspaceRow>[];
    for (final ws in list) {
      var anchorExists = false;
      try {
        anchorExists = await Directory(ws.anchorRoot).exists();
      } catch (_) {}
      final missing = <String>[];
      for (final p in ws.projects) {
        try {
          if (!await Directory(ws.projectRootFor(p.folder)).exists()) missing.add(p.folder);
        } catch (_) {
          missing.add(p.folder);
        }
      }
      final open = BlockerStore.openOf(await BlockerStore.instance.load(ws.anchorRoot)).length;
      rows.add(
          _WorkspaceRow(ws: ws, anchorExists: anchorExists, missingProjects: missing, openBlockers: open));
    }
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  bool _isCurrent(Workspace ws) => _norm(ws.anchorRoot) == _norm(widget.currentAnchorRoot ?? '');

  void _pick(_WorkspaceRow r) {
    if (!r.anchorExists) {
      WorkPlanUi.snack(
          context, 'Anchor folder ${r.ws.anchorRoot} is gone — forget this workspace or recreate it.',
          error: true);
      return;
    }
    Navigator.of(context).pop(r.ws);
  }

  void _create() {
    Navigator.of(context).pop();
    widget.onCreate?.call();
  }

  Future<void> _forget(_WorkspaceRow r) async {
    final ok = await WorkPlanUi.confirm(
      context,
      'Forget workspace "${r.ws.name}"?',
      'Removes workspace.json — and the anchor folder ${r.ws.anchorRoot} when it holds nothing but the shaper config and summary.md. '
          'The project folders, plans and blocker tasks are NOT touched; the projects can be re-registered as existing rows in a new workspace.',
      confirmLabel: 'Forget',
    );
    if (!ok || _busy || !mounted) return;
    setState(() => _busy = true);
    try {
      final removedAnchor = await WorkspaceStore.instance.forget(r.ws.anchorRoot);
      if (mounted) {
        WorkPlanUi.snack(
          context,
          removedAnchor
              ? 'Workspace "${r.ws.name}" forgotten, anchor folder removed.'
              : 'Workspace "${r.ws.name}" forgotten; the anchor folder stays (it holds more than the config).',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) WorkPlanUi.snack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _norm(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _rows;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.folder_special_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Workspaces${rows == null ? '' : ' (${rows.length})'}',
                    style: theme.textTheme.titleMedium),
              ),
              IconButton(
                  tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _busy ? null : _load),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Every workspace is saved in the meta store (workspace.json, blockers.json, plans) plus its anchor folder under ai_projects. '
            'Open switches the Micro Shaper page and the main-page project to that anchor.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Expanded(
            child: rows == null
                ? const Center(child: CircularProgressIndicator())
                : rows.isEmpty
                    ? Center(
                        child:
                            Text('No workspaces yet — create one below.', style: theme.textTheme.bodyMedium),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(top: 8, bottom: 16),
                        itemCount: rows.length,
                        itemBuilder: (context, i) => _rowCard(context, rows[i]),
                      ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Create workspace…'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowCard(BuildContext context, _WorkspaceRow r) {
    final theme = Theme.of(context);
    final ws = r.ws;
    final current = _isCurrent(ws);

    final IconData icon;
    final Color? color;
    if (current) {
      icon = Icons.check_circle;
      color = theme.colorScheme.primary;
    } else if (!r.isHealthy) {
      icon = Icons.warning_amber;
      color = Colors.amber.shade800;
    } else {
      icon = Icons.folder_special_outlined;
      color = null;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Row(
          children: [
            Expanded(
                child: Text(ws.name, style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
            if (current) WorkPlanUi.chip(context, 'current', color: theme.colorScheme.primary),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              WorkPlanUi.chip(context, '${ws.projects.length} project(s)'),
              for (final p in ws.projects)
                WorkPlanUi.chip(
                  context,
                  '${p.folder} · ${p.kind.label}${p.isExisting ? ' · existing' : ''}',
                  icon: Icons.folder_outlined,
                  color: r.missingProjects.contains(p.folder) ? theme.colorScheme.error : null,
                ),
              if (ws.hasBlueprint)
                WorkPlanUi.chip(context, 'blueprint (${ws.blueprintSource})',
                    icon: Icons.description_outlined),
              if (r.openBlockers > 0)
                WorkPlanUi.chip(context, '${r.openBlockers} blocker(s) open',
                    color: Colors.amber.shade800, icon: Icons.checklist_rtl),
              if (!r.anchorExists)
                WorkPlanUi.chip(context, 'anchor folder missing',
                    color: theme.colorScheme.error, icon: Icons.error_outline),
              if (r.missingProjects.isNotEmpty)
                WorkPlanUi.chip(context, 'missing: ${r.missingProjects.join(', ')}',
                    color: theme.colorScheme.error, icon: Icons.error_outline),
              WorkPlanUi.chip(context, 'updated ${WorkPlanUi.fmtDateTime(ws.updatedAt)}'),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton.icon(
              onPressed: _busy || current || !r.anchorExists ? null : () => _pick(r),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(current ? 'Open' : 'Open'),
            ),
            IconButton(
              tooltip: 'Forget workspace (keeps projects, plans, blockers)',
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              onPressed: _busy || current ? null : () => _forget(r),
            ),
          ],
        ),
        onTap: _busy || current || !r.anchorExists ? null : () => _pick(r),
      ),
    );
  }
}
