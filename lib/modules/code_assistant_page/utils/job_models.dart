import 'package:flutter/material.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/model_pricing.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

/// Represents a generator function used to produce a job's result.
typedef JobGenerator = Future<PersistableResult> Function(String prompt);

/// Shaper 2.0: the job kinds of the three core functions.
///
/// Ask:    generic
/// Images: imageCreate, artworkPipeline, artworkImagine
/// Build:  planCraft, planRevise, wpExecute, planReview
enum JobType {
  generic,
  imageCreate,
  artworkPipeline,
  artworkImagine,
  planCraft,
  planRevise,
  wpExecute,
  planReview,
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

/// High-level terminal outcome category used for deterministic tile rendering
/// and retry decisions.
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
    this.workPlanId,
    this.workPackageIndex,
    this.autoCommitEnabled = false,
    this.configSnapshot,
  })  : createdAt = DateTime.now(),
        status = JobStatus.queued;

  final String id;
  final JobType type;
  final String prompt;

  /// Anchor project root when the job started (meta-store key).
  final String basePathSnapshot;
  final DateTime createdAt;

  /// Optional display suffix (e.g. "scene 2 • image 1", "WP 3").
  final String? titleSuffix;

  /// Grouping metadata (artwork pipeline, auto-run batches).
  final String? parentId;
  final String? groupId;
  final int? iteration;

  /// Conversation metadata for generic assistant responses.
  final String? conversationId;
  final String? conversationAnswerId;

  /// Work-plan metadata for build stage jobs.
  final String? workPlanId;
  final int? workPackageIndex;

  /// Whether the manager may commit after this job's files were applied.
  /// Default false; auto-run sets it per applied WP.
  final bool autoCommitEnabled;

  /// Immutable config snapshot captured at job creation time.
  final ProjectConfigSnapshot? configSnapshot;

  /// The generator function captured at job creation time, enabling re-run.
  final JobGenerator generator;

  // Mutable fields managed by AiCodeJobManager
  JobStatus status;
  double? progress;
  String? error;
  PersistableResult? result;

  /// Set by the manager when the job reaches a terminal state.
  DateTime? finishedAt;

  /// Structured terminal outcome metadata (success/cancel/failure details).
  JobOutcomeDetails? outcome;

  /// Cooperative cancellation flag.
  bool isCancelled = false;

  bool get isTerminal =>
      status == JobStatus.success || status == JobStatus.error || status == JobStatus.cancelled;

  bool get isActive =>
      status == JobStatus.queued || status == JobStatus.running || status == JobStatus.saving;

  bool get isBuildStage => type.isBuildStage;

  /// Wall time so far (live while running, frozen when terminal).
  Duration get elapsed => (finishedAt ?? DateTime.now()).difference(createdAt);

  /// Token usage read from the raw provider response (all providers).
  StructuredCallUsage get usage => StructuredCallUsage.fromRawResponse(result?.rawJson);

  /// Estimated cost from the hardcoded price list; null when unknown.
  double? get estimatedCostUsd {
    final res = result;
    if (res == null) return null;
    if (res is ImageResult) {
      if (res.images.isEmpty) return null;
      return ModelPricing.imageCostUsd(usage.model, res.images.length);
    }
    return ModelPricing.estimateTextCostUsd(usage);
  }

  @override
  String toString() => 'GenerationJob(id: $id, type: $type, status: $status)';
}

extension JobTypeX on JobType {
  String get label {
    switch (this) {
      case JobType.generic:
        return 'Assistant';
      case JobType.imageCreate:
        return 'Create Image';
      case JobType.artworkPipeline:
        return 'Artwork Pipeline';
      case JobType.artworkImagine:
        return 'Imagine Artwork';
      case JobType.planCraft:
        return 'Craft Plan';
      case JobType.planRevise:
        return 'Revise Plan';
      case JobType.wpExecute:
        return 'Execute WP';
      case JobType.planReview:
        return 'Review Plan';
    }
  }

  IconData get icon {
    switch (this) {
      case JobType.generic:
        return Icons.assistant;
      case JobType.imageCreate:
        return Icons.image_outlined;
      case JobType.artworkPipeline:
        return Icons.hub;
      case JobType.artworkImagine:
        return Icons.auto_stories;
      case JobType.planCraft:
        return Icons.architecture;
      case JobType.planRevise:
        return Icons.edit_note;
      case JobType.wpExecute:
        return Icons.build_circle_outlined;
      case JobType.planReview:
        return Icons.fact_check_outlined;
    }
  }

  bool get isBuildStage =>
      this == JobType.planCraft ||
      this == JobType.planRevise ||
      this == JobType.wpExecute ||
      this == JobType.planReview;

  bool get isImageJob =>
      this == JobType.imageCreate || this == JobType.artworkPipeline || this == JobType.artworkImagine;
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
    }
  }
}
