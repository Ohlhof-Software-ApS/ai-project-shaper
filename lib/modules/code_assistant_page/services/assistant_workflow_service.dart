import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

class AssistantWorkflowService {
  AssistantWorkflowService._internal();

  static final AssistantWorkflowService instance = AssistantWorkflowService._internal();

  Future<void> savePlan({
    required String targetPath,
    required String prompt,
  }) async {
    final singleLinePrompt = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLinePrompt.isEmpty) {
      throw Exception('Please enter a plan prompt before saving.');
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

    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
    final coreFolderPaths = snapshot.activeFolderAbsPaths;

    if (attachCode && coreFolderPaths.isEmpty) {
      throw Exception(
        'Active config "${snapshot.configName}" has no configured core folders. '
        'Please fix project config before starting project discussion mode.',
      );
    }

    if (attachCode && autoWarn) {
      final configName = snapshot.configName;
      final allowedExts = await ProjectConfigProvider.getAllowedFileExtensions(
        rootPath,
        snapshot: snapshot,
      );
      final snapshotFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: rootPath,
        scopeFolderPaths: coreFolderPaths,
        snapshot: snapshot,
      );
      final fileNames = snapshotFiles.map((e) => e.filePath).join('\n');
      final debugString =
          "Active Config: $configName\nCore Folders: ${coreFolderPaths.join(', ')}\nAllowed Extensions: ${allowedExts.join(', ')}\nFiles:\n$fileNames";
      if (onAutoWarnRequest != null) {
        final proceed = await onAutoWarnRequest(debugString);
        if (!proceed) return null;
      }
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

    final snapshotContext = !attachCode
        ? null
        : await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
            rootPath: rootPath,
            scopeFolderPaths: coreFolderPaths,
            snapshot: snapshot,
          );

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
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
    final orchestrationScopes = snapshot.activeFolderAbsPaths;

    if (orchestrationScopes.isEmpty) {
      throw Exception(
        'Active config "${snapshot.configName}" has no configured core folders. '
        'Please configure coreProjectFolderNames before starting plan workflow.',
      );
    }

    // IMPORTANT: auto-warn is intentionally before any side effect (git branch creation).
    if (autoWarn) {
      final configName = snapshot.configName;
      final allowedExts = await ProjectConfigProvider.getAllowedFileExtensions(
        rootPath,
        snapshot: snapshot,
      );
      final snapshotFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: rootPath,
        scopeFolderPaths: orchestrationScopes,
        snapshot: snapshot,
      );
      final fileNames = snapshotFiles.map((e) => e.filePath).join('\n');
      final debugString =
          "Active Config: $configName\nCore Folders: ${orchestrationScopes.join(', ')}\nAllowed Extensions: ${allowedExts.join(', ')}\nFiles:\n$fileNames";
      if (onAutoWarnRequest != null) {
        final proceed = await onAutoWarnRequest(debugString);
        if (!proceed) return;
      }
    }

    // Side effects start only after user confirmed auto-warn dialog.
    await prepareOrchestrationGitBranch(
      flowName: flowName,
      root: rootPath,
    );

    final primaryScope = orchestrationScopes.first;

    final projectFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
      rootPath: rootPath,
      scopeFolderPaths: orchestrationScopes,
      snapshot: snapshot,
    );

    final assetList = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);

    final job = AiCodeJobManager.instance.startJob(
      type: JobType.plan,
      prompt: jobPrompt,
      basePathSnapshot: rootPath,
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
          scopeFolderPaths: orchestrationScopes,
        );
      },
    );

    // Critical: register scopes as soon as the plan job exists.
    GlobalJobStarter.instance.registerGroupScopes(job.id, orchestrationScopes);

    await _awaitJob(job);

    if (job.status == JobStatus.success && job.result is CodePlanResult && alwaysAutoRun) {
      await GlobalJobStarter.instance.runPlanWorkflowAuto(
        job,
        maxIterations: 10,
        globalContextImages: contextImages,
        onVisualReview: onVisualReviewRequest,
        isVisualReviewEnabled: () => visualReviewEnabled,
        scopeFolderPaths: orchestrationScopes,
        autoWarn: autoWarn,
        onAutoWarnRequest: onAutoWarnRequest,
      );
    }
  }

  Future<void> prepareOrchestrationGitBranch({
    required String flowName,
    required String root,
  }) async {
    if (root.trim().isEmpty || !Directory(root).existsSync()) {
      throw Exception('Pick a project first from the top-left project picker.');
    }

    final git = const GitClient();

    final inside = await git.run(
      ['rev-parse', '--is-inside-work-tree'],
      workingDirectory: root,
    );

    if (!inside.isSuccess) {
      throw Exception('Selected project is not a git repository. Initialize git first.');
    }

    await ensureDevBranchCheckedOut(
      git: git,
      root: root,
    );

    final baseCommitRes = await git.run(
      ['rev-parse', 'HEAD'],
      workingDirectory: root,
    );

    if (!baseCommitRes.isSuccess || baseCommitRes.stdout.trim().isEmpty) {
      throw Exception('Failed to read dev HEAD commit.');
    }

    final baseCommit = baseCommitRes.stdout.trim();
    final safeFlowName = sanitizeFlowName(flowName);
    final tempBranch = 'ai/${safeFlowName}_${DateTime.now().millisecondsSinceEpoch}';

    final createTemp = await git.run(
      ['checkout', '-b', tempBranch],
      workingDirectory: root,
    );

    if (!createTemp.isSuccess) {
      throw Exception(
        'Failed to create temporary branch "$tempBranch": '
        '${createTemp.stderr.trim().isEmpty ? createTemp.stdout.trim() : createTemp.stderr.trim()}',
      );
    }

    GitWorkflowContext.instance.setAllForRoot(
      root,
      workingBranch: tempBranch,
      baseBranch: 'dev',
      baseCommit: baseCommit,
      integrationBranch: 'dev',
    );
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
        throw Exception('Failed to checkout "dev": ${checkoutDev.stderr}');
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
        throw Exception('Cannot create "dev": neither "master" nor "main" exists.');
      }

      seedBranch = 'main';
    }

    final checkoutSeed = await git.run(
      ['checkout', seedBranch],
      workingDirectory: root,
    );

    if (!checkoutSeed.isSuccess) {
      throw Exception('Failed to checkout "$seedBranch": ${checkoutSeed.stderr}');
    }

    final createDev = await git.run(
      ['checkout', '-b', 'dev'],
      workingDirectory: root,
    );

    if (!createDev.isSuccess) {
      throw Exception('Failed to create "dev" from "$seedBranch": ${createDev.stderr}');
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
}
//TODO Close the remaining workflow escape hatches. In `AssistantWorkflowService.savePlan` and the `_savePlan` caller, resolve the active/captured config snapshot and reject the target file unless it is inside one configured folder and has an extension allowed by that matching folder policy; show a visible error and do not write `//PLAN` on rejection. Pass captured/active configured folder scopes into `MarkerCommentCleaner.cleanProject` from both page cleanup and orchestration cleanup so TODO/QUESTION/PLAN cleanup cannot affect files outside configured folders. When auto-warn is cancelled in orchestration child phases, call `GlobalJobStarter.markGroupCancelled` and stop/finalize without scheduling further child jobs or auto-resume. Remove or stop referencing the legacy current-scope/override UI methods and state in `AiCodeAssistantPage` (`_displayCoreFolder`, `_updateDisplayCoreFolder`, `_resolveGenericScopeFolder`, `_prepareGenericScopeAndRefresh`, and `setOverrideCoreProjectFolder` calls) so workflow behavior is driven only by active/captured config snapshots.
