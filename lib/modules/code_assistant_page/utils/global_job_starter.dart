import 'dart:async';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/constants.dart';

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
  Future<void> startImageFinetuneJob({
    required String prompt,
    required String imageBase64,
    required double imagePromptStrength,
    String? titleSuffix,
  }) async {
    final m = _manager;
    if (m == null) return; // not available

    final ds = BlackForestDatasourceImpl();
    Future<ImageResult> generator(String _) async {
      final res =
          await ds.createImageFromImage(prompt, imageBase64, imagePromptStrength: imagePromptStrength);
      res.styleFolderName = 'finetuned';
      return res;
    }

    m.startJob(
      type: JobType.imageFinetune,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
    );
  }
}
