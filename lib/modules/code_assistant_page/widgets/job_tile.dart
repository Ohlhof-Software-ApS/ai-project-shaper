import 'package:flutter/material.dart';
import 'dart:convert';

import '../utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'thumb.dart' as thumb;
import 'more_thumb.dart' as more_thumb;
import 'working_preview.dart';
import '../utils/global_job_starter.dart';

class JobTile extends StatelessWidget {
  const JobTile(
      {super.key, required this.job, required this.onRemove, required this.onRerun, this.onOpenResults});

  final GenerationJob job;
  final VoidCallback onRemove;
  final VoidCallback onRerun;
  final VoidCallback? onOpenResults;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Handle waiting state styling
    final isWaiting = job.status == JobStatus.waiting;
    final tileColor = isWaiting ? Colors.amber.withOpacity(0.15) : null;

    Widget leadingIconFor(JobStatus s) {
      switch (s) {
        case JobStatus.queued:
          return const Icon(Icons.schedule);
        case JobStatus.running:
          return const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2));
        case JobStatus.saving:
          return const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2));
        case JobStatus.success:
          return Icon(Icons.check_circle, color: colorScheme.primary);
        case JobStatus.error:
          return Icon(Icons.error_outline, color: colorScheme.error);
        case JobStatus.cancelled:
          return const Icon(Icons.cancel);
        case JobStatus.waiting:
          return const Icon(Icons.pending_actions, color: Colors.amber);
      }
    }

    final subtitleText = Text(
      job.prompt.length > 140 ? job.prompt.substring(0, 140) + '…' : job.prompt,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    Widget? previewRow;
    if (job.status == JobStatus.success) {
      if (job.result is ImageResult) {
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
      } else if (job.result is ScreenshotReviewResult) {
        final res = job.result as ScreenshotReviewResult;
        if (res.originalImageBase64 != null) {
          try {
            final bytes = base64Decode(res.originalImageBase64!);
            previewRow = Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  thumb.Thumb(img: bytes),
                  const SizedBox(width: 8),
                  // Also show pass/fail badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: res.passed ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: res.passed ? Colors.green : Colors.red),
                    ),
                    child: Text(
                      res.passed ? 'PASS' : 'FAIL',
                      style: TextStyle(
                        fontSize: 10, 
                        fontWeight: FontWeight.bold,
                        color: res.passed ? Colors.green[800] : Colors.red[800],
                      ),
                    ),
                  )
                ],
              ),
            );
          } catch (_) {
            // ignore decode error
          }
        }
      }
    }

    final head = StringBuffer(job.type.label);
    if ((job.titleSuffix ?? '').isNotEmpty) head.write(' - ${job.titleSuffix}');

    final isChild = job.parentId != null;
    final chipTexts = <String>[];
    if (job.groupId != null) {
      final gid = job.groupId!;
      chipTexts.add('group ${gid.substring(0, gid.length >= 6 ? 6 : gid.length)}');
    }
    if (job.iteration != null) chipTexts.add('iter ${job.iteration}');
    chipTexts.add(job.type.label.toLowerCase());

    final tile = ListTile(
      tileColor: tileColor,
      onTap: isWaiting
          ? () => GlobalJobStarter.instance.executePendingUI(job.id, context)
          : onOpenResults,
      contentPadding: EdgeInsets.only(
        left: isChild ? 20 : 8,
        right: 8,
        top: 6,
        bottom: 6,
      ),
      leading: leadingIconFor(job.status),
      title: Row(
        // Optimized layout: keep title compact while allowing a rich preview in subtitle
        children: [
          if (isChild) ...[
            const Text('↳ ', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
          Icon(job.type.icon, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(head.toString(), overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(
            _fmtTime(job.createdAt),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          if (isChild) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.surfaceVariant,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(chipTexts.join(' • '), style: Theme.of(context).textTheme.bodySmall),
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
          Row(
            children: [
              Flexible(
                child: Text(
                  'Saved to: ${job.basePathSnapshot}',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
            ],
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
          if (job.status == JobStatus.running || job.status == JobStatus.saving) ...[
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: WorkingPreview(
                height: 220,
                progress: job.progress,
                label: job.status == JobStatus.saving ? 'Saving results…' : 'Working…',
              ),
            ),
          ],
          Wrap(
            spacing: 6,
            children: [
              IconButton(
                onPressed: onRerun,
                icon: const Icon(Icons.refresh),
                tooltip: 'Re-run job',
              ),
              if (onOpenResults != null)
                IconButton(
                  onPressed: onOpenResults,
                  icon: const Icon(Icons.visibility),
                  tooltip: 'View results',
                ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.close),
                tooltip: 'Remove',
              ),
            ],
          ),
        ],
      ),
    );

    if (!isChild) return tile;

    // Add a subtle left border and background for child jobs
    return Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: colorScheme.outlineVariant, width: 3)),
        color: colorScheme.surface.withOpacity(0.02),
      ),
      child: tile,
    );
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
