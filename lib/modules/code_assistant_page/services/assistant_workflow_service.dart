import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/work_plan/work_plan_stages.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/auto_warn_debug_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';

/// Shaper 2.0: Ask + Images.
///
/// - [askGenericAssistantWithParams]: General Assistant (no code), Project
///   Discussion (scoped code) and Discuss Build (scoped code + sparring
///   posture via [kDiscussBuildAddendum]); optional active plan as context.
/// - [runArtworkPipeline]: imagine → n images per scene, all with the same
///   [ImageGenerationOptions] (aspect/resolution for both providers,
///   model/quality/background for OpenAI).
///
/// The plan/orchestration workflows live in WorkPlanService.
class AssistantWorkflowService {
  AssistantWorkflowService._internal();

  static final AssistantWorkflowService instance = AssistantWorkflowService._internal();

  Future<void> runArtworkPipeline({
    required String promptInput,
    required List<ContextImage> contextImages,
    required ImageGenerationOptions imageOptions,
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
      ..writeln('- image options: ${imageOptions.label}')
      ..writeln('- started: ${DateTime.now()}');

    final parentJob = AiCodeJobManager.instance.startJob(
      type: JobType.artworkPipeline,
      prompt: promptInput,
      generator: (_) async => SimpleTextResult(
        fileName: 'artwork_pipeline/summary_${DateTime.now().millisecondsSinceEpoch}.md',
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
                  options: imageOptions,
                  contextImages: contextImages,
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

  /// [discussBuild] appends the sparring posture (no code output, ends with
  /// assumptions to confirm). [planContext] attaches the active plan overview
  /// as a context section so the discussion can happen WITH the plan.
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
    bool discussBuild = false,
    WorkPlan? planContext,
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

      final debugString = AutoWarnDebugBuilder.build(
        phaseLabel:
            discussBuild ? 'discuss build with attached code' : 'project discussion with attached code',
        anchorRootPath: rootPath,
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

    final extraContextSections = <String>[];

    if (attachCode) {
      final assetList = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);
      if (assetList.isNotEmpty) {
        extraContextSections.add('### AVAILABLE ASSET LIST ### \n\n $assetList');
      }
    }

    if (planContext != null) {
      extraContextSections.add(
        '### ACTIVE WORK PLAN (context — the plan we are currently executing or shaping) ###\n\n'
        '${planContext.toContextMarkdown(includeDetails: false)}\n'
        '### END ACTIVE WORK PLAN ###',
      );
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
          contextSections: extraContextSections.isEmpty ? null : extraContextSections,
          instructionAddendum: discussBuild ? kDiscussBuildAddendum : null,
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
}
