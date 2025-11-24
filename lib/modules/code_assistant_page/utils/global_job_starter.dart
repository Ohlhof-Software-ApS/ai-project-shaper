import 'dart:async';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/constants.dart';
import 'image_finetune_mode.dart';
import 'workflow_orchestrator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';

/// Global starter to allow starting new jobs from deeper parts of the UI (e.g. result viewers, editors)
class GlobalJobStarter {
  GlobalJobStarter._();
  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  void attach(AiCodeJobManager manager) {
    _manager = manager;
  }

  void detach(AiCodeJobManager manager) {
    if (identical(_manager, manager)) _manager = null;
  }

  /// Starts an image finetune job using BlackForestDatasourceImpl with supplied image and strength.
  /// You can choose between creating a new image from the imagePrompt (createFromImage) or
  /// updating the same image based on new input (updateImage).
  Future<void> startImageFinetuneJob({
    required String prompt,
    required String imageBase64,
    double? imagePromptStrength,
    FinetuneMode mode = FinetuneMode.createFromImage,
    String? titleSuffix,
  }) async {
    final m = _manager;
    if (m == null) return; // not available

    final ds = BlackForestDatasourceImpl();
    Future<ImageResult> generator(String _) async {
      if (mode == FinetuneMode.updateImage) {
        final res = await ds.updateImage(prompt: prompt, imagePromptBase64: imageBase64);
        res.styleFolderName = 'finetuned_update';
        return res;
      } else {
        final res = await ds.createImageFromImage(
          prompt,
          imageBase64,
          imagePromptStrength: imagePromptStrength ?? 0.1,
        );
        res.styleFolderName = 'finetuned_from_image';
        return res;
      }
    }

    m.startJob(
      type: JobType.imageFinetune,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
    );
  }

  /// Generic helper to start any sub-job tied to a group (e.g. a plan workflow).
  /// - parentId: id of the immediate parent job (usually the plan job)
  /// - groupId: id of the overarching group (use the plan job id)
  /// - iteration: current iteration number (starting at 1)
  GenerationJob? startSubJob({
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    String? titleSuffix,
    String? parentId,
    String? groupId,
    int? iteration,
  }) {
    final m = _manager;
    if (m == null) return null;
    return m.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
    );
  }

  /// Runs an automated plan workflow cycle for a given plan job.
  /// Delegates to WorkflowOrchestrator to manage apply -> update -> review loops.
  Future<void> runPlanWorkflowAuto(GenerationJob planJob, {int maxIterations = 3}) async {
    final m = _manager;
    if (m == null) return;
    final ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final orchestrator = WorkflowOrchestrator(manager: m, aiDataSource: ds);
    await orchestrator.runAutoPlanCycle(planJob: planJob, maxIterations: maxIterations);
  }
}
