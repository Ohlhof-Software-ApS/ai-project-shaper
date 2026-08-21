import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_repo_resolver.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/auto_warn_debug_builder.dart';

class AssistantWorkflowService {
  AssistantWorkflowService._internal();

  static final AssistantWorkflowService instance = AssistantWorkflowService._internal();

  Future<void> savePlan({
    required String targetPath,
    required String prompt,
    required String rootPath,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final singleLinePrompt = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLinePrompt.isEmpty) {
      throw Exception('Please enter a plan prompt before saving.');
    }

    final snapshot = configSnapshot ?? await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);

    final normalizedRoot = _normalizePath(rootPath);
    final snapshotRoot = _normalizePath(snapshot.projectRootPath);
    if (snapshotRoot != normalizedRoot) {
      throw Exception(
        'Captured config snapshot belongs to a different project root. '
        'Snapshot root: ${snapshot.projectRootPath}, requested root: $rootPath',
      );
    }

    final policy = snapshot.matchingFolderPolicyForAbsolutePath(targetPath);
    if (policy == null) {
      throw Exception('Target path is outside active config folder policies.');
    }

    // WP3: //PLAN comments are writes; read-only scopes never accept them.
    if (policy.isReadOnly) {
      throw Exception(
        'Target path is inside READ-ONLY scope "${policy.folderRelPath}". '
        'Read-only scopes are context-only and never accept writes.',
      );
    }

    final normalizedPath = targetPath.replaceAll('\\', '/');
    final slashIndex = normalizedPath.lastIndexOf('/');
    final extIndex = normalizedPath.lastIndexOf('.');
    final ext =
        (extIndex > slashIndex && extIndex > 0) ? normalizedPath.substring(extIndex).toLowerCase() : '';

    if (!policy.effectiveAllowedFileExtensions.contains(ext)) {
      throw Exception(
        'File extension "$ext" is not allowed in configured folder "${policy.folderRelPath}". '
        'Allowed: ${(policy.effectiveAllowedFileExtensions.toList()..sort()).join(', ')}',
      );
    }

    final singleLinePlanComment = '//PLAN $singleLinePrompt';
    final file = File(targetPath);

    if (!await file.exists()) {
      throw Exception('Selected file does not exist: $targetPath');
    }

    final existingContent = await file.readAsString();
    final updatedContent =
        existingContent.isEmpty ? '$singleLinePlanComment\n' : '$singleLinePlanComment\n$existingContent';

    await file.writeAsString(updatedContent);
  }

  Future<void> runArtworkPipeline({
    required String promptInput,
    required List<ContextImage> contextImages,
    required String imageAspectRatio,
    required String imageResolution,
    required int imagesPerScene,
    required int numberOfScenes,
    required String rootPath,
  }) async {
    String fileName = 'image';

    if (promptInput.contains('::')) {
      final split = promptInput.split('::');
      promptInput = split.last;
      fileName = split.first;
    }

    if (promptInput.isEmpty) {
      throw Exception('Please enter a subject/description for the artwork pipeline.');
    }

    final summary = StringBuffer()
      ..writeln('# Artwork Pipeline Run')
      ..writeln('- images per scene: $imagesPerScene')
      ..writeln('- scenes: $numberOfScenes')
      ..writeln('- started: ${DateTime.now()}');

    final parentJob = AiCodeJobManager.instance.startJob(
      type: JobType.artworkPipeline,
      prompt: promptInput,
      generator: (_) async => SimpleTextResult(
        fileName: 'artwork_pipeline_summary.md',
        content: summary.toString(),
        commitMessage: 'added artwork summary pipeline files',
      ),
      basePathSnapshot: rootPath,
      titleSuffix: '',
    );

    for (int i = 1; i <= numberOfScenes; i++) {
      GlobalJobStarter.instance.startSubJob(
        type: JobType.artworkImagine,
        prompt: 'Imagine artwork for scene $i',
        basePathSnapshot: rootPath,
        generator: (_) async {
          final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(rootPath);
          final ds = AiSourceFactory.create(
            projectRoot: rootPath,
            additionalInstructions: addIns,
          );

          final imagineRes = await ds.imagineArtwork(
            input: promptInput,
            contextImages: contextImages,
          );

          for (int j = 1; j <= imagesPerScene; j++) {
            final batchIndex = j;

            GlobalJobStarter.instance.startSubJob(
              type: JobType.imageCreate,
              prompt: imagineRes.description,
              basePathSnapshot: rootPath,
              generator: (p) async {
                final imgAddIns = await ProjectConfigProvider.getAdditionalAiInstructions(rootPath);
                final dsImage = AiSourceFactory.createImageGenerator(
                  projectRoot: rootPath,
                  additionalInstructions: imgAddIns,
                );

                final res = await dsImage.createImage(
                  p,
                  contextImages: contextImages,
                  aspectRatio: imageAspectRatio,
                  resolution: imageResolution,
                );

                res.styleFolderName = 'pipeline';
                res.baseFileName = fileName;
                res.batchIndex = batchIndex;
                res.batchSize = imagesPerScene;
                res.pairedText = imagineRes.description;

                return res;
              },
              titleSuffix: 'scene $i • image $j',
              parentId: parentJob.id,
              groupId: parentJob.id,
              iteration: i,
            );
          }

          return imagineRes;
        },
        titleSuffix: 'scene $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
    }
  }

  Future<GenerationJob?> askGenericAssistantWithParams({
    required String prompt,
    required bool attachCode,
    required bool useGoogleSearch,
    required List<ContextImage> contextImages,
    required String? overrideConversationId,
    required String rootPath,
    ConversationSummary? selectedConversation,
    required bool autoWarn,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) async {
    final provider = AiSourceFactory.effectiveProvider();
    if (prompt.isEmpty) return null;

    ProjectConfigSnapshot? snapshot;
    List<String> coreFolderPaths = const [];

    try {
      snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
      coreFolderPaths = snapshot.activeFolderAbsPaths;

      if (attachCode && coreFolderPaths.isEmpty) {
        throw Exception(
          'Active config "${snapshot.configName}" has no configured core folders. '
          'Please fix project config before starting project discussion mode.',
        );
      }
    } catch (e) {
      if (attachCode) {
        return AiCodeJobManager.instance.startFailedJob(
          type: JobType.generic,
          prompt: prompt,
          basePathSnapshot: rootPath,
          errorMessage: 'Config Preflight Failed:\n$e',
        );
      }
    }

    final List<ProjectFile>? snapshotContext = !attachCode
        ? null
        : await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
            rootPath: rootPath,
            scopeFolderPaths: coreFolderPaths,
            snapshot: snapshot,
          );

    if (attachCode && autoWarn) {
      if (onAutoWarnRequest == null) {
        throw Exception('auto-warn is enabled but no warning modal callback is available.');
      }

      final debugString = _buildAutoWarnDebugString(
        phaseLabel: 'project discussion with attached code',
        rootPath: rootPath,
        snapshot: snapshot,
        scopeFolderPaths: coreFolderPaths,
        projectFiles: snapshotContext ?? const <ProjectFile>[],
      );

      final proceed = await onAutoWarnRequest(debugString);
      if (!proceed) return null;
    }

    final primaryScope = coreFolderPaths.isNotEmpty ? coreFolderPaths.first : null;

    final selectedConversationId = overrideConversationId ?? selectedConversation?.id;

    final conversationManager = ConversationManager.instance;
    final conversation = selectedConversationId != null
        ? await conversationManager.loadConversation(selectedConversationId, rootPath: rootPath)
        : await conversationManager.createConversation(rootPath: rootPath);

    final conversationId =
        conversation?.id ?? (await conversationManager.createConversation(rootPath: rootPath)).id;
    final historyJson = await conversationManager.buildHistoryJsonForIds([conversationId], rootPath);

    List<String>? extraContextSections;
    if (attachCode) {
      final assetList = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);
      if (assetList.isNotEmpty) {
        extraContextSections = ['### AVAILABLE ASSET LIST ### \n\n $assetList'];
      }
    }

    await conversationManager.addPrompt(
      conversationId: conversationId,
      prompt: prompt,
      rootPath: rootPath,
    );

    final answerId = conversationManager.newAnswerId();

    final job = AiCodeJobManager.instance.startJob(
      type: JobType.generic,
      prompt: prompt,
      conversationId: conversationId,
      conversationAnswerId: answerId,
      basePathSnapshot: rootPath,
      configSnapshot: attachCode ? snapshot : null,
      generator: (p) async {
        final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
          rootPath,
          scopeFolderPath: primaryScope,
          snapshot: snapshot,
        );

        final ds = AiSourceFactory.create(
          projectRoot: rootPath,
          additionalInstructions: addIns,
        );

        final res = await ds.genericPrompt(
          p,
          contextImages: contextImages,
          useGoogleSearch: useGoogleSearch,
          conversationHistoryJson: historyJson,
          projectFiles: snapshotContext,
          contextSections: extraContextSections,
        );

        final fileName =
            '$kPlanningMetaDir/conversation_$conversationId/answer_${conversationId}_$answerId.md';

        final updated = SimpleTextResult(
          fileName: fileName,
          content: res.content,
          commitMessage: res.commitMessage,
          rawJson: res.rawJson,
        );

        await conversationManager.addAnswer(
          conversationId: conversationId,
          answer: res.content,
          rootPath: rootPath,
          modelLabel: AiSourceFactory.providerLabel(provider),
          answerId: answerId,
        );

        return updated;
      },
    );

    return job;
  }

  Future<void> startPlanWorkflow({
    required String flowName,
    required String jobPrompt,
    required String planDataSourceInput,
    required String rootPath,
    required bool applyOverrideSelection,
    required List<ContextImage> contextImages,
    required bool alwaysAutoRun,
    required bool visualReviewEnabled,
    String? conversationHistoryJson,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReviewRequest,
    required bool autoWarn,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) async {
    ProjectConfigSnapshot snapshot;
    List<String> orchestrationScopes;

    try {
      snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
      orchestrationScopes = snapshot.activeFolderAbsPaths;

      if (orchestrationScopes.isEmpty) {
        throw Exception(
          'Active config "${snapshot.configName}" has no configured core folders. '
          'Please configure coreProjectFolderNames before starting plan workflow.',
        );
      }

      // WP3: plan workflows produce writes; at least one writable scope required.
      if (snapshot.writeFolderPolicies.isEmpty) {
        throw Exception(
          'Active config "${snapshot.configName}" has only READ-ONLY scopes. '
          'A plan workflow requires at least one writable scope.',
        );
      }
    } catch (e) {
      AiCodeJobManager.instance.startFailedJob(
        type: JobType.plan,
        prompt: jobPrompt,
        basePathSnapshot: rootPath,
        errorMessage: 'Config Preflight Failed:\n$e',
      );
      return;
    }

    List<ProjectFile>? preBranchSnapshotFiles;

    // IMPORTANT: auto-warn is intentionally before any side effect (git branch creation).
    if (autoWarn) {
      if (onAutoWarnRequest == null) {
        throw Exception('auto-warn is enabled but no warning modal callback is available.');
      }

      preBranchSnapshotFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: rootPath,
        scopeFolderPaths: orchestrationScopes,
        snapshot: snapshot,
      );

      final debugString = _buildAutoWarnDebugString(
        phaseLabel: 'root plan workflow start',
        rootPath: rootPath,
        snapshot: snapshot,
        scopeFolderPaths: orchestrationScopes,
        projectFiles: preBranchSnapshotFiles,
      );

      final proceed = await onAutoWarnRequest(debugString);
      if (!proceed) return;
    }

    // Side effects start only after user confirmed auto-warn dialog.
    // WP4: git preflight failures become a visible failed job instead of an
    // unhandled exception.
    try {
      await prepareOrchestrationGitBranch(
        flowName: flowName,
        root: rootPath,
        snapshot: snapshot,
      );
    } catch (e) {
      AiCodeJobManager.instance.startFailedJob(
        type: JobType.plan,
        prompt: jobPrompt,
        basePathSnapshot: rootPath,
        errorMessage: 'Git Preflight Failed:\n$e',
      );
      return;
    }

    final primaryScope = orchestrationScopes.first;

    final projectFiles = preBranchSnapshotFiles ??
        await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
          rootPath: rootPath,
          scopeFolderPaths: orchestrationScopes,
          snapshot: snapshot,
        );

    final assetList = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);

    final job = AiCodeJobManager.instance.startJob(
      type: JobType.plan,
      prompt: jobPrompt,
      basePathSnapshot: rootPath,
      configSnapshot: snapshot,
      generator: (_) async {
        final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
          rootPath,
          scopeFolderPath: primaryScope,
          snapshot: snapshot,
        );

        final ds = AiSourceFactory.create(
          projectRoot: rootPath,
          additionalInstructions: addIns,
        );

        return ds.planImplementation(
          planDataSourceInput,
          contextImages: contextImages,
          projectFiles: projectFiles,
          conversationHistoryJson: conversationHistoryJson,
          contextSections: ['### AVAILABLE ASSET LIST ### \n\n $assetList'],
          configSnapshot: snapshot,
        );
      },
    );

    // Critical: register immutable config + auto-warn group state as soon as the
    // root plan job exists. This matters even when alwaysAutoRun == false,
    // because a later result-viewer auto-loop/rerun should inherit the same
    // job-start policy.
    GlobalJobStarter.instance.registerGroupSnapshot(job.id, snapshot);
    GlobalJobStarter.instance.registerGroupAutoWarn(
      job.id,
      enabled: autoWarn,
      onAutoWarnRequest: onAutoWarnRequest,
    );

    await _awaitJob(job);

    if (job.status == JobStatus.success && job.result is CodePlanResult && alwaysAutoRun) {
      await GlobalJobStarter.instance.runPlanWorkflowAuto(
        job,
        maxIterations: 10,
        globalContextImages: contextImages,
        onVisualReview: onVisualReviewRequest,
        isVisualReviewEnabled: () => visualReviewEnabled,
        configSnapshot: snapshot,
        autoWarn: autoWarn,
        onAutoWarnRequest: onAutoWarnRequest,
      );
    }
  }

  /// WP4: multi-repo branch preflight.
  ///
  /// - Resolves the git repo root of every WRITE scope (fail loud if missing).
  /// - Creates the SAME `ai/<flow>_<ts>` branch in every participating repo
  ///   (all-or-nothing: any failure rolls back branches created so far).
  /// - Registers per-repo branch context and the repo set for the anchor root.
  Future<void> prepareOrchestrationGitBranch({
    required String flowName,
    required String root,
    required ProjectConfigSnapshot snapshot,
  }) async {
    if (root.trim().isEmpty || !Directory(root).existsSync()) {
      throw Exception('Pick a project first from the top-left project picker.');
    }

    final git = const GitClient();

    final repoRoots = await GitRepoResolver.resolveWriteRepoRoots(
      snapshot: snapshot,
      git: git,
    );

    final safeFlowName = sanitizeFlowName(flowName);
    final tempBranch = 'ai/${safeFlowName}_${DateTime.now().millisecondsSinceEpoch}';

    final prepared = <String>[];

    try {
      for (final repoRoot in repoRoots) {
        final inside = await git.run(
          ['rev-parse', '--is-inside-work-tree'],
          workingDirectory: repoRoot,
        );

        if (!inside.isSuccess) {
          throw Exception('"$repoRoot" is not a git repository. Initialize git first.');
        }

        await ensureDevBranchCheckedOut(git: git, root: repoRoot);

        final baseCommitRes = await git.run(
          ['rev-parse', 'HEAD'],
          workingDirectory: repoRoot,
        );

        if (!baseCommitRes.isSuccess || baseCommitRes.stdout.trim().isEmpty) {
          throw Exception('Failed to read dev HEAD commit in "$repoRoot".');
        }

        final baseCommit = baseCommitRes.stdout.trim();

        final createTemp = await git.run(
          ['checkout', '-b', tempBranch],
          workingDirectory: repoRoot,
        );

        if (!createTemp.isSuccess) {
          throw Exception(
            'Failed to create temporary branch "$tempBranch" in "$repoRoot": '
            '${createTemp.stderr.trim().isEmpty ? createTemp.stdout.trim() : createTemp.stderr.trim()}',
          );
        }

        prepared.add(repoRoot);

        GitWorkflowContext.instance.setAllForRoot(
          repoRoot,
          workingBranch: tempBranch,
          baseBranch: 'dev',
          baseCommit: baseCommit,
          integrationBranch: 'dev',
        );
      }
    } catch (e) {
      // All-or-nothing rollback: undo branches created in earlier repos.
      for (final repoRoot in prepared.reversed) {
        try {
          await git.run(['checkout', 'dev'], workingDirectory: repoRoot);
          await git.run(['branch', '-D', tempBranch], workingDirectory: repoRoot);
        } catch (_) {
          print('Rollback of "$tempBranch" failed in "$repoRoot"; manual cleanup may be required.');
        }
        GitWorkflowContext.instance.clearBranchInfoForRoot(repoRoot);
      }

      GitWorkflowContext.instance.clearRepoRootsForAnchor(root);
      rethrow;
    }

    GitWorkflowContext.instance.setRepoRootsForAnchor(root, repoRoots);
  }

  Future<void> ensureDevBranchCheckedOut({
    required GitClient git,
    required String root,
  }) async {
    final devExists = await localBranchExists(
      git: git,
      root: root,
      branch: 'dev',
    );

    if (devExists) {
      final checkoutDev = await git.run(
        ['checkout', 'dev'],
        workingDirectory: root,
      );

      if (!checkoutDev.isSuccess) {
        throw Exception('Failed to checkout "dev" in "$root": ${checkoutDev.stderr}');
      }

      return;
    }

    String seedBranch = 'master';

    final masterExists = await localBranchExists(
      git: git,
      root: root,
      branch: 'master',
    );

    if (!masterExists) {
      final mainExists = await localBranchExists(
        git: git,
        root: root,
        branch: 'main',
      );

      if (!mainExists) {
        throw Exception('Cannot create "dev" in "$root": neither "master" nor "main" exists.');
      }

      seedBranch = 'main';
    }

    final checkoutSeed = await git.run(
      ['checkout', seedBranch],
      workingDirectory: root,
    );

    if (!checkoutSeed.isSuccess) {
      throw Exception('Failed to checkout "$seedBranch" in "$root": ${checkoutSeed.stderr}');
    }

    final createDev = await git.run(
      ['checkout', '-b', 'dev'],
      workingDirectory: root,
    );

    if (!createDev.isSuccess) {
      throw Exception('Failed to create "dev" from "$seedBranch" in "$root": ${createDev.stderr}');
    }
  }

  Future<bool> localBranchExists({
    required GitClient git,
    required String root,
    required String branch,
  }) async {
    final res = await git.run(
      ['show-ref', '--verify', '--quiet', 'refs/heads/$branch'],
      workingDirectory: root,
    );

    return res.isSuccess;
  }

  String sanitizeFlowName(String flowName) {
    var out = flowName.trim().toLowerCase();
    out = out.replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
    out = out.replaceAll(RegExp(r'-+'), '-');
    out = out.replaceAll(RegExp(r'^-+'), '');
    out = out.replaceAll(RegExp(r'-+$'), '');
    if (out.isEmpty) return 'orchestration';
    return out;
  }

  Future<void> _awaitJob(GenerationJob job) async {
    while (true) {
      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) {
        break;
      }

      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  String _buildAutoWarnDebugString({
    required String phaseLabel,
    required String rootPath,
    required ProjectConfigSnapshot? snapshot,
    required List<String> scopeFolderPaths,
    required List<ProjectFile> projectFiles,
  }) {
    // WP5: single shared builder for auto-warn content across all flows.
    return AutoWarnDebugBuilder.build(
      phaseLabel: phaseLabel,
      anchorRootPath: rootPath,
      snapshot: snapshot,
      scopeFolderPaths: scopeFolderPaths,
      projectFiles: projectFiles,
    );
  }

  String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}
