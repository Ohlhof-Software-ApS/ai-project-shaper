import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

/// Persistable result for generated images. Accepts a list of base64 PNGs
/// and saves them into {projectRootPath}/assets/generated/<timestamp>.png
/// on saveToDisk.
class ImageResult extends PersistableResult {
  final List<Uint8List> images;

  ImageResult(this.images);

  factory ImageResult.fromBase64List(List<String> b64) {
    final bytes = b64.map((s) => base64Decode(s)).toList();
    return ImageResult(bytes);
  }

  @override
  Map<String, String> filesToPersist() {
    // Not used; binary write is handled in saveToDisk override.
    return const {};
  }

  @override
  Future<String> saveToDisk({required String basePath}) async {
    // Ignore the given basePath; save into project assets directory as required.
    // final projectRoot = currentGlobalEditorRootPath;
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final tsJustDate = ts.substring(0, 8);
    final outDir = Directory('$basePath/assets/generated/$tsJustDate');
    await outDir.create(recursive: true);

    for (int i = 0; i < images.length; i++) {
      final suffix = images.length > 1 ? '_$i' : '';
      final file = File('${outDir.path}/$ts$suffix.png').absolute;
      await file.writeAsBytes(images[i]);
      // ignore: avoid_print
      print('saved image: ${file.path}');
    }

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}
