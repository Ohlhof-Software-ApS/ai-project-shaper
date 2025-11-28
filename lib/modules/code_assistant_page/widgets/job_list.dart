import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/job_manager.dart';
import '../utils/job_models.dart';
import 'job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';

// Added: ability to view results of finished jobs (Markdown and Dart code)
class JobList extends StatelessWidget {
  const JobList({super.key, required this.manager});

  final AiCodeJobManager manager;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        final jobs = manager.jobs;
        if (jobs.isEmpty) {
          return const SizedBox.shrink();
        }

        return Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history),
                    const SizedBox(width: 8),
                    Text('Generation jobs', style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    if (manager.jobs.any((j) => j.status == JobStatus.success || j.status == JobStatus.error))
                      TextButton.icon(
                        onPressed: manager.clearFinished,
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Clear finished'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // Scrollable list inside the card
                Flexible(
                  child: ListView.separated(
                    itemCount: jobs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final j = jobs[index];

                      final canOpen = j.status == JobStatus.success &&
                          (j.result is PersistableResult || j.result is ImageResult);

                      // Build navigation list of finished jobs with viewable results
                      final navigableJobs = jobs
                          .where((e) => e.status == JobStatus.success && (e.result is PersistableResult || e.result is ImageResult))
                          .toList();

                      return _JobTile(
                        job: j,
                        onRemove: () => manager.removeJob(j.id),
                        onRerun: () {
                          final newJob = manager.rerunJob(j);
                          GlobalJobStarter.instance.watchAndMaybeResume(newJob);
                        },
                        onOpenResults: canOpen
                            ? () => JobResultViewer.open(
                                  context: context,
                                  job: j,
                                  allJobs: navigableJobs,
                                )
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile({required this.job, required this.onRemove, required this.onRerun, this.onOpenResults});

  final GenerationJob job;
  final VoidCallback onRemove;
  final VoidCallback onRerun;
  final VoidCallback? onOpenResults;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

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
      }
    }

    final subtitleText = Text(
      job.prompt.length > 140 ? job.prompt.substring(0, 140) + '…' : job.prompt,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    Widget? previewRow;
    if (job.status == JobStatus.success && job.result is ImageResult) {
      final imgs = (job.result as ImageResult).images;
      if (imgs.isNotEmpty) {
        final maxPreview = 3;
        final count = imgs.length;
        final toShow = count > maxPreview ? maxPreview : count;
        final remain = count - toShow;
        previewRow = Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              for (int i = 0; i < toShow; i++) ...[
                _Thumb(img: imgs[i]),
                if (i != toShow - 1 || remain > 0) const SizedBox(width: 6),
              ],
              if (remain > 0) _MoreThumb(count: remain),
            ],
          ),
        );
      }
    }

    final head = StringBuffer(job.type.label);
    if ((job.titleSuffix ?? '').isNotEmpty) head.write(' - ${job.titleSuffix}');

    final isChild = job.parentId != null;
    final chipTexts = <String>[];
    if (job.groupId != null) chipTexts.add('group ${job.groupId!.substring(0, job.groupId!.length >= 6 ? 6 : job.groupId!.length)}');
    if (job.iteration != null) chipTexts.add('iter ${job.iteration}');
    chipTexts.add(job.type.label.toLowerCase());

    final tile = ListTile(
      onTap: onOpenResults,
      contentPadding: EdgeInsets.only(
        left: isChild ? 20 : 8,
        right: 8,
        top: 6,
        bottom: 6,
      ),
      leading: leadingIconFor(job.status),
      title: Row(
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
              if (job.status == JobStatus.running || job.status == JobStatus.saving)
                Expanded(
                  child: LinearProgressIndicator(value: job.progress),
                ),
            ],
          ),
          if (job.status == JobStatus.error && job.error != null) ...[
            const SizedBox(height: 4),
            Text(job.error!, style: TextStyle(color: colorScheme.error)),
          ],
        ],
      ),
      trailing: Wrap(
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

class _Thumb extends StatelessWidget {
  const _Thumb({required this.img});
  final Uint8List img;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 56,
        height: 56,
        // color: Theme.of(context).colorScheme.surfaceVariant,
        color: Colors.green,
        child: Image.memory(img, fit: BoxFit.cover),
      ),
    );
  }
}

class _MoreThumb extends StatelessWidget {
  const _MoreThumb({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        color: cs.secondaryContainer,
        child: Text(
          '+$count',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: cs.onSecondaryContainer),
        ),
      ),
    );
  }
}
