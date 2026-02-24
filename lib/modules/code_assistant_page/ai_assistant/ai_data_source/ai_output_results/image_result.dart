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

  // Optional base file name to control file naming; will be slugified.
  String? baseFileName;

  // Optional batch metadata to create _i suffix across related jobs
  int? batchIndex; // 1-based position in the batch
  int? batchSize; // total items in the batch

  /// Optional paired text to persist alongside each image using the same base
  /// file name but with .md extension. Example use: imagined description per scene.
  String? pairedText;

  // Saved file paths after saveToDisk
  List<String>? savedFilePaths;
  String? savedDirPath;

  ImageResult(this.images, {required super.commitMessage});

  factory ImageResult.fromBase64List(List<String> b64) {
    final bytes = b64.map((s) => base64Decode(s)).toList();
    return ImageResult(bytes, commitMessage: kEmptyCm);
  }

  @override
  Map<String, String> filesToPersist() {
    // Not used; binary write is handled in saveToDisk override.
    return const {};
  }

  @override
  Future<String> saveToDisk({required String basePath, bool treatBaseAsProjectRoot = true}) async {
    // Save into project assets directory as required.
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final reverseTimestamp = ts.split('').reversed.join();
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
      String fileBase;
      if ((baseFileName ?? '').trim().isNotEmpty) {
        final slug = PersistantFileHelper.toSnakeSlug(baseFileName!.trim());
        fileBase = '${slug}_$reverseTimestamp';
        // prefer explicit batch suffix if provided
        if ((batchSize ?? 0) > 1 && (batchIndex ?? 0) > 0) {
          fileBase = '${fileBase}_${batchIndex}';
        } else if (images.length > 1) {
          fileBase = '${fileBase}_${i + 1}';
        }
      } else {
        // legacy timestamp-based naming
        final suffix = images.length > 1 ? '_$i' : '';
        fileBase = '$ts$suffix';
      }

      final pngFile = File('${outDir.path}/$fileBase.png').absolute;
      await pngFile.writeAsBytes(images[i]);
      written.add(pngFile.path);
      // ignore: avoid_print
      print('saved image: ${pngFile.path}');

      // Optional: paired markdown next to image
      final text = pairedText;
      if (text != null && text.trim().isNotEmpty) {
        final mdFile = File('${outDir.path}/$fileBase.md').absolute;
        await mdFile.writeAsString(text);
        // ignore: avoid_print
        print('saved paired text: ${mdFile.path}');
      }
    }

    savedFilePaths = written;
    savedDirPath = outDir.path;

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}
//TODO Update `ImageResult.saveToDisk` to check if `rawJsonResponse` is not null, and if so, write a `response_raw.json` file in the same output directory.
