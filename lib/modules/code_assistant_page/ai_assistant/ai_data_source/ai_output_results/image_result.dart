import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

/// Persistable result for generated images. Accepts a list of base64 PNGs
/// and saves them into {projectRootPath}/assets/generated/{timestamp}.png
/// on saveToDisk.
class ImageResult extends PersistableResult {
  final List<Uint8List> images;

  // Optional style folder name to nest images below date directory
  String? styleFolderName;

  // Saved file paths after saveToDisk
  List<String>? savedFilePaths;
  String? savedDirPath;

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
    // Save into project assets directory as required.
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final tsJustDate = ts.substring(0, 8);

    // Build style segment
    String styleSegment = styleFolderName?.trim() ?? '';
    if (styleSegment.isNotEmpty) {
      styleSegment = PersistantFileHelper.toSnakeSlug('like $styleSegment');
    } else {
      styleSegment = PersistantFileHelper.toSnakeSlug('like no specific style');
    }

    final outDir = Directory('$basePath/assets/generated/$tsJustDate/$styleSegment');
    await outDir.create(recursive: true);

    final written = <String>[];
    for (int i = 0; i < images.length; i++) {
      final suffix = images.length > 1 ? '_$i' : '';
      final file = File('${outDir.path}/$ts$suffix.png').absolute;
      await file.writeAsBytes(images[i]);
      written.add(file.path);
      // ignore: avoid_print
      print('saved image: ${file.path}');
    }

    savedFilePaths = written;
    savedDirPath = outDir.path;

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}
