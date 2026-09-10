import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:flutter/material.dart';

typedef LiveWorkPlanWidgetBuilder = Widget Function(
  BuildContext context,
  WorkPlan? plan,
  Future<void> Function() refresh,
);

/// Shaper 2.0 / WP5: rebuilds with the latest persisted state of ONE plan.
///
/// Active plan → follows [WorkPlanStore.activePlanNotifier]; any plan → loads
/// from disk on init and on [refresh]. [fallback] is shown until the store
/// answered (e.g. the plan snapshot carried by a job result).
class LiveWorkPlan extends StatefulWidget {
  const LiveWorkPlan({
    super.key,
    required this.projectRoot,
    required this.planId,
    required this.builder,
    this.fallback,
  });

  final String projectRoot;
  final String planId;
  final WorkPlan? fallback;
  final LiveWorkPlanWidgetBuilder builder;

  @override
  State<LiveWorkPlan> createState() => _LiveWorkPlanState();
}

class _LiveWorkPlanState extends State<LiveWorkPlan> {
  final WorkPlanStore _store = WorkPlanStore.instance;

  WorkPlan? _plan;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _plan = widget.fallback;
    _store.activePlanNotifier.addListener(_onActiveChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant LiveWorkPlan oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.planId != widget.planId || oldWidget.projectRoot != widget.projectRoot) {
      _plan = widget.fallback;
      _loaded = false;
      _load();
    }
  }

  @override
  void dispose() {
    _store.activePlanNotifier.removeListener(_onActiveChanged);
    super.dispose();
  }

  void _onActiveChanged() {
    final active = _store.activePlan;
    if (active == null || active.id != widget.planId || !mounted) return;
    setState(() => _plan = active);
  }

  Future<void> _load() async {
    final p = await _store.load(widget.projectRoot, widget.planId);
    if (!mounted) return;
    setState(() {
      _plan = p ?? widget.fallback;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded && _plan == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return widget.builder(context, _plan, _load);
  }
}

/// Shared chips, colors and dialogs for the build result views.
class WorkPlanUi {
  WorkPlanUi._();

  static Widget chip(BuildContext context, String text, {Color? color, IconData? icon}) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: c), const SizedBox(width: 4)],
          Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c)),
        ],
      ),
    );
  }

  static Color planStatusColor(WorkPlanStatus s) {
    switch (s) {
      case WorkPlanStatus.planned:
        return Colors.blueGrey;
      case WorkPlanStatus.executing:
        return Colors.blue;
      case WorkPlanStatus.done:
        return Colors.green;
    }
  }

  static Color wpStatusColor(WorkPackageStatus s, ThemeData theme) {
    switch (s) {
      case WorkPackageStatus.pending:
        return theme.colorScheme.onSurfaceVariant;
      case WorkPackageStatus.running:
        return theme.colorScheme.primary;
      case WorkPackageStatus.generated:
        return Colors.amber.shade800;
      case WorkPackageStatus.applied:
        return Colors.green.shade700;
      case WorkPackageStatus.failed:
        return theme.colorScheme.error;
      case WorkPackageStatus.skipped:
        return Colors.grey;
    }
  }

  static Widget wpStatusIcon(WorkPackageStatus s, ThemeData theme, {double size = 18}) {
    switch (s) {
      case WorkPackageStatus.pending:
        return Icon(Icons.radio_button_unchecked, size: size);
      case WorkPackageStatus.running:
        return SizedBox(width: size, height: size, child: const CircularProgressIndicator(strokeWidth: 2));
      case WorkPackageStatus.generated:
        return Icon(Icons.hourglass_bottom, size: size, color: Colors.amber.shade800);
      case WorkPackageStatus.applied:
        return Icon(Icons.check_circle, size: size, color: Colors.green.shade700);
      case WorkPackageStatus.failed:
        return Icon(Icons.error_outline, size: size, color: theme.colorScheme.error);
      case WorkPackageStatus.skipped:
        return Icon(Icons.remove_circle_outline, size: size, color: Colors.grey);
    }
  }

  static Color assumptionColor(AssumptionStatus s) {
    switch (s) {
      case AssumptionStatus.open:
        return Colors.orange.shade800;
      case AssumptionStatus.confirmed:
        return Colors.green.shade700;
      case AssumptionStatus.adjusted:
        return Colors.blue.shade700;
    }
  }

  static Color applyKindColor(FileApplyKind k, ThemeData theme) {
    switch (k) {
      case FileApplyKind.replace:
        return theme.colorScheme.primary;
      case FileApplyKind.create:
        return Colors.green.shade700;
      case FileApplyKind.possiblePathMistake:
        return Colors.amber.shade800;
      case FileApplyKind.blocked:
        return theme.colorScheme.error;
    }
  }

  static IconData applyKindIcon(FileApplyKind k) {
    switch (k) {
      case FileApplyKind.replace:
        return Icons.edit_document;
      case FileApplyKind.create:
        return Icons.add_circle_outline;
      case FileApplyKind.possiblePathMistake:
        return Icons.help_outline;
      case FileApplyKind.blocked:
        return Icons.block;
    }
  }

  static String fmtDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  static String languageForPath(String path) {
    final idx = path.lastIndexOf('.');
    if (idx == -1) return '';
    final ext = path.substring(idx + 1).toLowerCase();
    switch (ext) {
      case 'dart':
        return 'dart';
      case 'ts':
      case 'tsx':
        return 'tsx';
      case 'js':
      case 'jsx':
        return 'jsx';
      case 'yaml':
      case 'yml':
        return 'yaml';
      case 'json':
        return 'json';
      case 'md':
        return 'markdown';
      case 'html':
        return 'html';
      case 'css':
      case 'scss':
        return 'css';
      case 'sql':
        return 'sql';
      default:
        return ext;
    }
  }

  static Future<bool> confirm(
    BuildContext context,
    String title,
    String body, {
    String confirmLabel = 'OK',
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: SizedBox(width: 560, child: SingleChildScrollView(child: Text(body))),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(confirmLabel)),
            ],
          ),
        ) ??
        false;
  }

  /// Returns null when cancelled, the (possibly empty) text otherwise.
  static Future<String?> promptText(
    BuildContext context, {
    required String title,
    String? description,
    String? hint,
    String initial = '',
    int minLines = 1,
    String confirmLabel = 'OK',
  }) async {
    final ctrl = TextEditingController(text: initial);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 680,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (description != null) ...[
                Text(description, style: Theme.of(ctx).textTheme.bodySmall),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: ctrl,
                autofocus: true,
                minLines: minLines,
                maxLines: minLines < 3 ? 3 : 24,
                decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: Text(confirmLabel)),
        ],
      ),
    );
    ctrl.dispose();
    return res;
  }

  static void snack(BuildContext context, String msg, {bool error = false}) {
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? cs.error : null,
        content: Text(msg, style: error ? TextStyle(color: cs.onError) : null),
      ),
    );
  }
}
