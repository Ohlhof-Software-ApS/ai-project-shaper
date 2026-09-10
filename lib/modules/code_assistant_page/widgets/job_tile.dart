import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/model_pricing.dart';
import 'package:flutter/material.dart';

import '../utils/job_models.dart';
import 'more_thumb.dart' as more_thumb;
import 'thumb.dart' as thumb;
import 'working_preview.dart';

class JobTile extends StatelessWidget {
  const JobTile({
    super.key,
    required this.job,
    required this.onRemove,
    required this.onRerun,
    this.onOpenResults,
  });

  final GenerationJob job;
  final VoidCallback onRemove;
  final VoidCallback onRerun;
  final VoidCallback? onOpenResults;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    Color? groupTint;
    if (job.groupId != null) {
      final int hash = job.groupId!.hashCode.abs();
      final double hue = (hash % 360).toDouble();
      groupTint = HSLColor.fromAHSL(0.12, hue, 0.6, 0.5).toColor();
    } else if (job.isBuildStage) {
      groupTint = colorScheme.primary.withOpacity(0.06);
    }

    final String projectName = _projectNameFromPath(job.basePathSnapshot);
    final snapshot = job.configSnapshot;

    final String scopeLabel;
    if (snapshot == null || snapshot.folderPolicies.isEmpty) {
      scopeLabel = 'no config snapshot';
    } else {
      scopeLabel = snapshot.folderPolicies.map((p) {
        final label = p.folderRelPath.trim().isEmpty ? '.' : p.folderRelPath;
        return p.isReadOnly ? '$label (RO)' : label;
      }).join(', ');
    }

    final isChild = job.parentId != null;

    final chipTexts = <String>[
      projectName,
      if (snapshot != null) 'cfg ${snapshot.configName}',
      if (snapshot?.isWorkspaceMode == true) 'workspace',
      scopeLabel,
      if (job.workPackageIndex != null) 'WP ${job.workPackageIndex}',
      if (job.groupId != null) 'grp ${_shortId(job.groupId!, 4)}',
      if (job.iteration != null) 'iter ${job.iteration}',
      job.type.label.toLowerCase(),
    ];

    Widget leadingIconFor(JobStatus s) {
      switch (s) {
        case JobStatus.queued:
          return const Icon(Icons.schedule);
        case JobStatus.running:
        case JobStatus.saving:
          return const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2));
        case JobStatus.success:
          return Icon(Icons.check_circle, color: colorScheme.primary);
        case JobStatus.error:
          return Icon(Icons.error_outline, color: colorScheme.error);
        case JobStatus.cancelled:
          return const Icon(Icons.cancel, color: Colors.orange);
      }
    }

    final subtitleText = Text(
      job.prompt.length > 140 ? '${job.prompt.substring(0, 140)}…' : job.prompt,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    Widget? previewRow;
    if (job.status == JobStatus.success && job.result is ImageResult) {
      final imgs = (job.result as ImageResult).images;
      if (imgs.isNotEmpty) {
        const maxPreview = 3;
        final count = imgs.length;
        final toShow = count > maxPreview ? maxPreview : count;
        final remain = count - toShow;
        previewRow = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              for (int i = 0; i < toShow; i++) ...[
                thumb.Thumb(img: imgs[i]),
                if (i != toShow - 1 || remain > 0) const SizedBox(width: 6),
              ],
              if (remain > 0) more_thumb.MoreThumb(count: remain),
            ],
          ),
        );
      }
    }

    final head = StringBuffer(job.type.label);
    if ((job.titleSuffix ?? '').isNotEmpty) head.write(' - ${job.titleSuffix}');

    final stateBadge = _buildStateBadge(context);
    final failureBadges = _buildFailureBadges(context);
    final meterBadges = _buildMeterBadges(context);

    final tile = ListTile(
      tileColor: groupTint,
      onTap: onOpenResults,
      contentPadding: EdgeInsets.only(left: isChild ? 20 : 8, right: 8, top: 6, bottom: 6),
      leading: leadingIconFor(job.status),
      title: Row(
        children: [
          if (isChild) const Text('↳ ', style: TextStyle(fontWeight: FontWeight.bold)),
          Icon(job.type.icon, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(head.toString(), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          stateBadge,
          const SizedBox(width: 8),
          _ElapsedChip(job: job),
          const SizedBox(width: 8),
          Text(
            _fmtTime(job.createdAt),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          if (isChild) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  chipTexts.join(' • '),
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          subtitleText,
          if (previewRow != null) previewRow,
          const SizedBox(height: 6),
          if (!isChild)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: chipTexts
                  .map(
                    (text) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        text,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          if (!isChild) const SizedBox(height: 6),
          if (meterBadges.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: meterBadges),
          if (meterBadges.isNotEmpty) const SizedBox(height: 6),
          if (failureBadges.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: failureBadges),
          if (failureBadges.isNotEmpty) const SizedBox(height: 6),
          Text(
            'Project: ${job.basePathSnapshot}',
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
          if (job.status == JobStatus.error && job.error != null) ...[
            const SizedBox(height: 4),
            Text(job.error!, style: TextStyle(color: colorScheme.error)),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (job.status == JobStatus.running || job.status == JobStatus.saving)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: WorkingPreview(
                height: 220,
                progress: job.progress,
                label: job.status == JobStatus.saving ? 'Saving results…' : 'Working…',
              ),
            ),
          Wrap(
            spacing: 6,
            children: [
              IconButton(onPressed: onRerun, icon: const Icon(Icons.refresh), tooltip: 'Re-run job'),
              if (onOpenResults != null)
                IconButton(
                    onPressed: onOpenResults, icon: const Icon(Icons.visibility), tooltip: 'View results'),
              IconButton(onPressed: onRemove, icon: const Icon(Icons.close), tooltip: 'Remove'),
            ],
          ),
        ],
      ),
    );

    if (!isChild) return tile;

    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: colorScheme.outlineVariant, width: 3)),
        color: colorScheme.surface.withOpacity(0.02),
      ),
      child: tile,
    );
  }

  /// Tokens + estimated cost (terminal jobs only; usage comes from the raw
  /// provider response so generic and build jobs alike show it).
  List<Widget> _buildMeterBadges(BuildContext context) {
    if (!job.isTerminal || job.status == JobStatus.cancelled) return const <Widget>[];
    final out = <Widget>[];
    final usage = job.usage;
    if (usage.isKnown) out.add(_badge(context, usage.label, color: Colors.blueGrey));
    if (usage.model.isNotEmpty) out.add(_badge(context, usage.model, color: Colors.blueGrey));
    final cost = job.estimatedCostUsd;
    if (cost != null) {
      out.add(_badge(context, '~${ModelPricing.formatUsd(cost)}', color: Colors.teal));
    } else if (usage.isKnown) {
      out.add(_badge(context, 'price unknown for "${usage.model}"', color: Colors.blueGrey));
    }
    return out;
  }

  Widget _buildStateBadge(BuildContext context) {
    final theme = Theme.of(context);
    final outcome = job.outcome;

    final String label;
    Color bg;
    Color fg;

    switch (job.status) {
      case JobStatus.success:
        label = 'SUCCESS';
        bg = Colors.green.withOpacity(0.18);
        fg = Colors.green.shade800;
        break;
      case JobStatus.cancelled:
        label = 'CANCELLED';
        bg = Colors.orange.withOpacity(0.20);
        fg = Colors.orange.shade900;
        break;
      case JobStatus.error:
        label = outcome?.category.label ?? 'FAILED';
        bg = theme.colorScheme.errorContainer;
        fg = theme.colorScheme.onErrorContainer;
        break;
      case JobStatus.running:
      case JobStatus.saving:
      case JobStatus.queued:
        label = job.status.label.toUpperCase();
        bg = theme.colorScheme.secondaryContainer;
        fg = theme.colorScheme.onSecondaryContainer;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: fg)),
    );
  }

  List<Widget> _buildFailureBadges(BuildContext context) {
    final outcome = job.outcome;
    if (outcome == null) return const <Widget>[];

    final out = <Widget>[];

    if (job.status == JobStatus.cancelled) {
      out.add(_badge(context, 'User cancelled', color: Colors.orange));
      if ((outcome.phase ?? '').trim().isNotEmpty) {
        out.add(_badge(context, 'phase: ${outcome.phase}', color: Colors.orange));
      }
      return out;
    }

    if (job.status != JobStatus.error) return out;

    final reason = outcome.reasonLabel.trim();
    if (reason.isNotEmpty) out.add(_badge(context, reason, color: Colors.red));

    if (outcome.statusCode != null && !reason.contains('HTTP ${outcome.statusCode}')) {
      out.add(_badge(context, 'HTTP ${outcome.statusCode}', color: Colors.red));
    }

    if ((outcome.detailsCode ?? '').trim().isNotEmpty) {
      out.add(_badge(context, outcome.detailsCode!, color: Colors.red));
    }

    if ((outcome.phase ?? '').trim().isNotEmpty) {
      out.add(_badge(context, 'phase: ${outcome.phase}', color: Colors.red));
    }

    out.add(_badge(context, outcome.retryable ? 'retryable' : 'non-retryable', color: Colors.blueGrey));

    return out;
  }

  Widget _badge(BuildContext context, String text, {required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _shortId(String value, int max) => value.length <= max ? value : value.substring(0, max);

  String _projectNameFromPath(String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    final parts = normalized.split('/').where((e) => e.trim().isNotEmpty).toList(growable: false);
    if (parts.isEmpty) return Platform.pathSeparator;
    return parts.last;
  }
}

/// Elapsed wall time: ticks every second while the job is active, freezes
/// at `finishedAt` afterwards.
class _ElapsedChip extends StatefulWidget {
  const _ElapsedChip({required this.job});

  final GenerationJob job;

  @override
  State<_ElapsedChip> createState() => _ElapsedChipState();
}

class _ElapsedChipState extends State<_ElapsedChip> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _ElapsedChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.job.isActive) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = widget.job.isActive;
    final color = active ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            ModelPricing.formatDuration(widget.job.elapsed),
            style: theme.textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
