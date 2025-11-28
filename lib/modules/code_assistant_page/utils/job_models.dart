// lib/modules/code_assistant_page/utils/job_models.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:flutter/material.dart';

/// Represents a generator function used to produce a job's result.
typedef JobGenerator = Future<PersistableResult> Function(String prompt);

/// Types of AI code generation jobs supported by the page.
enum JobType {
  ui,
  functionality,
  refactor,
  update,
  allInOne,
  allInOneGame,
  allInOneWeb,
  evaluate,
  plan,
  review, // NEW
  taskApply, // NEW: applying TODO tasks into files
  imageCreate,
  imageRate,
  imageFinetune,
  // NEW: artwork pipeline and prompt crafting
  artworkPipeline,
  artworkPrompt,
  // NEW: imagination step before prompt crafting
  artworkImagine,
  // NEW: parent grouping for batches of imageCreate jobs
  imageBatch,
}

/// Status of a job in the job manager.
enum JobStatus {
  queued,
  running,
  saving,
  success,
  error,
  cancelled,
}

/// Immutable snapshot for display + mutable fields updated by the manager.
class GenerationJob {
  GenerationJob({
    required this.id,
    required this.type,
    required this.prompt,
    required this.basePathSnapshot,
    required this.generator,
    this.titleSuffix,
    this.parentId,
    this.groupId,
    this.iteration,
  })  : createdAt = DateTime.now(),
        status = JobStatus.queued;

  final String id;
  final JobType type;
  final String prompt;
  final String basePathSnapshot; // snapshot of the selected path when the job started
  final DateTime createdAt;

  // Optional style/context suffix for display in queues (e.g., selected artwork style)
  final String? titleSuffix;

  // Grouping metadata
  final String? parentId;
  final String? groupId;
  final int? iteration;

  // The generator function captured at job creation time, enabling re-run.
  final JobGenerator generator;

  // Mutable fields managed by AiCodeJobManager
  JobStatus status;
  double? progress; // 0..1 when known. Null if not available.
  String? error;
  PersistableResult? result; // CodeResult or CodeUpdateResult

  // Cooperative cancellation flag. When true, _run() will stop and skip saving results.
  bool isCancelled = false;

  @override
  String toString() => 'GenerationJob(id: $id, type: $type, status: $status)';
}

extension JobTypeX on JobType {
  String get label {
    switch (this) {
      case JobType.ui:
        return 'Generate UI';
      case JobType.functionality:
        return 'Generate Functionality';
      case JobType.refactor:
        return 'Ask for Refactoring';
      case JobType.update:
        return 'Continue Implementation';
      case JobType.allInOne:
        return 'All in One';
      case JobType.allInOneGame:
        return 'All in One - Game';
      case JobType.allInOneWeb:
        return 'All in One - Web';
      case JobType.evaluate:
        return 'Generate Evaluation';
      case JobType.plan:
        return 'Plan Implementation';
      case JobType.review:
        return 'Review';
      case JobType.taskApply:
        return 'Apply Tasks';
      case JobType.imageCreate:
        return 'Create Image';
      case JobType.imageRate:
        return 'Rate Image';
      case JobType.imageFinetune:
        return 'Finetune Image';
      case JobType.artworkPipeline:
        return 'Artwork Pipeline';
      case JobType.artworkPrompt:
        return 'Artwork Prompt';
      case JobType.artworkImagine:
        return 'Imagine Artwork';
      case JobType.imageBatch:
        return 'Image Batch';
    }
  }

  IconData get icon {
    switch (this) {
      case JobType.ui:
        return Icons.auto_awesome;
      case JobType.functionality:
        return Icons.extension;
      case JobType.refactor:
        return Icons.build_circle;
      case JobType.update:
        return Icons.playlist_add;
      case JobType.allInOne:
        return Icons.all_inclusive;
      case JobType.allInOneGame:
        return Icons.sports_esports;
      case JobType.allInOneWeb:
        return Icons.language;
      case JobType.evaluate:
        return Icons.checklist_rtl;
      case JobType.plan:
        return Icons.rule_folder_outlined;
      case JobType.review:
        return Icons.rate_review_outlined;
      case JobType.taskApply:
        return Icons.task_alt;
      case JobType.imageCreate:
        return Icons.image_outlined;
      case JobType.imageRate:
        return Icons.rate_review_outlined;
      case JobType.imageFinetune:
        return Icons.brush_outlined;
      case JobType.artworkPipeline:
        return Icons.hub;
      case JobType.artworkPrompt:
        return Icons.image_search;
      case JobType.artworkImagine:
        return Icons.auto_stories;
      case JobType.imageBatch:
        return Icons.collections;
    }
  }
}
//TODO Add new JobType.gitSummary to the JobType enum and extend JobTypeX label/icon mappings. Use label “Git Summary” and an appropriate icon (e.g., Icons.history or Icons.description). Verify JobList doesn’t need special-casing (it already renders PersistableResult).
//TODO Add a new JobType.gitSummary and provide label/icon mappings so it displays in the job list. Details: - In the JobType enum, add `gitSummary` at the end to avoid shifting existing indexes. - In JobTypeX.label switch, map to 'Git Summary'. - In JobTypeX.icon switch, map to Icons.history (or Icons.description) for a clear summary visual. - Verify JobList uses .label and .icon (it does) so no additional UI changes are needed.
