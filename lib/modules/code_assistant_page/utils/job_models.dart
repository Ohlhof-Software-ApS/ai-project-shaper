import 'package:flutter/material.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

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
  review,
  taskApply,
  imageCreate,
  imageRate,
  imageFinetune,
  artworkPipeline,
  artworkPrompt,
  artworkImagine,
  imageBatch,
  gitSummary,
  generic,
  visualReview,
  qaFlow, // Deprecated/Legacy, kept if needed or removed if unused. Refactored into update/run.
  qaUpdate,
  qaRun,
}

/// Status of a job in the job manager.
enum JobStatus {
  queued,
  running,
  saving,
  success,
  error,
  cancelled,
  waiting,
}

/// High-level terminal outcome category used for deterministic tile rendering
/// and retry orchestration.
enum JobOutcomeCategory {
  success,
  userCancelled,
  httpFailure,
  networkFailure,
  parseFailure,
  unknownFailure,
}

extension JobOutcomeCategoryX on JobOutcomeCategory {
  String get label {
    switch (this) {
      case JobOutcomeCategory.success:
        return 'SUCCESS';
      case JobOutcomeCategory.userCancelled:
        return 'USER_CANCELLED';
      case JobOutcomeCategory.httpFailure:
        return 'HTTP_FAILURE';
      case JobOutcomeCategory.networkFailure:
        return 'NETWORK_FAILURE';
      case JobOutcomeCategory.parseFailure:
        return 'PARSE_FAILURE';
      case JobOutcomeCategory.unknownFailure:
        return 'UNKNOWN_FAILURE';
    }
  }

  bool get isFailure {
    return this == JobOutcomeCategory.httpFailure ||
        this == JobOutcomeCategory.networkFailure ||
        this == JobOutcomeCategory.parseFailure ||
        this == JobOutcomeCategory.unknownFailure;
  }
}

/// Structured terminal outcome metadata for a job.
///
/// This is intentionally kept simple and UI-friendly:
/// - [reasonLabel] should be concise and human readable (e.g. HTTP 500,
///   HTTP 200 - invalid JSON, Timeout, User cancelled).
/// - [detailsCode] should be stable/machine-readable when available.
class JobOutcomeDetails {
  final JobOutcomeCategory category;
  final bool terminal;
  final bool retryable;
  final int? statusCode;
  final String reasonLabel;
  final String? detailsCode;
  final String? phase;
  final String? message;
  final Map<String, dynamic>? diagnostics;

  const JobOutcomeDetails({
    required this.category,
    required this.terminal,
    required this.retryable,
    required this.reasonLabel,
    this.statusCode,
    this.detailsCode,
    this.phase,
    this.message,
    this.diagnostics,
  });

  const JobOutcomeDetails.success()
      : category = JobOutcomeCategory.success,
        terminal = true,
        retryable = false,
        statusCode = null,
        reasonLabel = 'Success',
        detailsCode = 'SUCCESS',
        phase = 'complete',
        message = null,
        diagnostics = null;

  const JobOutcomeDetails.userCancelled({String reason = 'User cancelled'})
      : category = JobOutcomeCategory.userCancelled,
        terminal = true,
        retryable = false,
        statusCode = null,
        reasonLabel = reason,
        detailsCode = 'USER_CANCELLED',
        phase = 'cancel',
        message = null,
        diagnostics = null;

  bool get isFailure => category.isFailure;

  Map<String, dynamic> toJson() => {
        'category': category.name,
        'terminal': terminal,
        'retryable': retryable,
        'statusCode': statusCode,
        'reasonLabel': reasonLabel,
        'detailsCode': detailsCode,
        'phase': phase,
        'message': message,
        'diagnostics': diagnostics,
      };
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
    this.conversationId,
    this.conversationAnswerId,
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

  // Conversation metadata for generic assistant responses
  final String? conversationId;
  final String? conversationAnswerId;

  // The generator function captured at job creation time, enabling re-run.
  final JobGenerator generator;

  // Mutable fields managed by AiCodeJobManager
  JobStatus status;
  double? progress; // 0..1 when known. Null if not available.
  String? error;
  PersistableResult? result; // CodeResult or CodeUpdateResult

  /// Structured terminal outcome metadata (success/cancel/failure details).
  JobOutcomeDetails? outcome;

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
      case JobType.gitSummary:
        return 'Git Summary';
      case JobType.generic:
        return 'Generic Assistant';
      case JobType.visualReview:
        return 'Human Review';
      case JobType.qaFlow:
        return 'QA Flow';
      case JobType.qaUpdate:
        return 'Run Update Tests';
      case JobType.qaRun:
        return 'Run Tests / Agentic QA';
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
      case JobType.gitSummary:
        return Icons.history;
      case JobType.generic:
        return Icons.assistant;
      case JobType.visualReview:
        return Icons.person_search;
      case JobType.qaFlow:
        return Icons.fact_check;
      case JobType.qaUpdate:
        return Icons.update;
      case JobType.qaRun:
        return Icons.science_outlined;
    }
  }
}

extension JobStatusX on JobStatus {
  String get label {
    switch (this) {
      case JobStatus.queued:
        return 'Queued';
      case JobStatus.running:
        return 'Running';
      case JobStatus.saving:
        return 'Saving';
      case JobStatus.success:
        return 'Success';
      case JobStatus.error:
        return 'Error';
      case JobStatus.cancelled:
        return 'Cancelled';
      case JobStatus.waiting:
        return 'Waiting for input';
    }
  }

  IconData get icon {
    switch (this) {
      case JobStatus.queued:
        return Icons.schedule;
      case JobStatus.running:
        return Icons.autorenew;
      case JobStatus.saving:
        return Icons.save;
      case JobStatus.success:
        return Icons.check_circle;
      case JobStatus.error:
        return Icons.error_outline;
      case JobStatus.cancelled:
        return Icons.cancel;
      case JobStatus.waiting:
        return Icons.pending_actions;
    }
  }
}
