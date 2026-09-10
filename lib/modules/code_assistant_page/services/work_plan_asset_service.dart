import 'dart:io';
import 'dart:typed_data';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/work_plan_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';

/// Shaper 2.0: the human-in-the-loop counterpart of the factory's S3.
///
/// The plan's asset manifest says WHAT images the build needs and WHERE the
/// code references them; this service works the list off:
/// - [existence]  exists/missing per manifest path (Assets tab badges),
/// - [generateAsset]  one image job from the entry's prompt + aspect ratio
///   (honoured on BOTH providers — OpenAI computes its size from it),
///   optionally written straight to the manifest path when done,
/// - [placeFile]  copies a picked file (e.g. one of nine pipeline candidates)
///   to the manifest path.
///
/// Asset paths live OUTSIDE the code write policy on purpose (public/,
/// assets/ …) — this is an operator action, not an AI write. The only gate is
/// path safety: project-relative, no traversal, inside the effective root,
/// image extension. Generated images are PNG; a manifest path with another
/// extension is written as `.png` and the caller is told.
class WorkPlanAssetService {
  WorkPlanAssetService._();

  static final WorkPlanAssetService instance = WorkPlanAssetService._();

  static const Set<String> _imageExts = {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.svg'};
  static const Set<String> _pngCompatible = {'.png', '.jpg', '.jpeg'};

  /// Effective root the manifest paths are relative to.
  Future<String> effectiveRoot(WorkPlan plan) async {
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(plan.projectRoot);
    return _norm(snapshot.effectiveRootPath);
  }

  Future<Map<String, bool>> existence(WorkPlan plan) async {
    final out = <String, bool>{};
    if (plan.assetManifest.isEmpty) return out;
    final root = await effectiveRoot(plan);
    for (final a in plan.assetManifest) {
      try {
        final abs = _resolveTarget(root, a.path);
        out[a.path] = await File(abs).exists();
      } catch (_) {
        out[a.path] = false;
      }
    }
    return out;
  }

  /// Starts an image job for [asset]. With [placeIntoProject] the first
  /// generated image is written to the manifest path once the call returns
  /// (the job result additionally lands in the anchor project's
  /// assets/generated as always). [options] carries resolution and the
  /// OpenAI knobs; the aspect ratio ALWAYS comes from the manifest entry.
  GenerationJob generateAsset({
    required WorkPlan plan,
    required PlannedAsset asset,
    required bool placeIntoProject,
    ImageGenerationOptions options = const ImageGenerationOptions(),
  }) {
    if (!asset.isGeneratable) {
      throw WorkPlanServiceException(
        'Asset "${asset.path}" has no generation prompt (source: ${asset.source.name}). Use "Place file…" instead.',
      );
    }

    final root = plan.projectRoot;
    final effective = options.copyWith(aspectRatio: ImageAspectRatios.normalize(asset.aspectRatio));

    return AiCodeJobManager.instance.startJob(
      type: JobType.imageCreate,
      prompt: asset.prompt,
      titleSuffix: 'asset ${asset.fileName} · ${effective.aspectRatio}',
      basePathSnapshot: root,
      workPlanId: plan.id,
      generator: (p) async {
        final ds = AiSourceFactory.createImageGenerator(
          projectRoot: root,
          additionalInstructions: ProjectConfigProvider.currentAdditional,
        );

        final res = await ds.createImage(p, options: effective);
        res.styleFolderName = 'plan_assets';
        res.baseFileName = PersistantFileHelper.toSnakeSlug(asset.baseName);

        var note = 'Options: ${effective.label}\n\nPrompt:\n$p';
        if (placeIntoProject && res.images.isNotEmpty) {
          final placed = await placeBytes(plan: plan, asset: asset, bytes: res.images.first);
          note =
              'Placed at: ${placed.relPath}${placed.extensionChanged ? ' (extension changed to .png — adjust the reference or convert)' : ''}\n\n$note';
        }
        res.pairedText = note;
        return res;
      },
    );
  }

  /// Copies [sourceAbsPath] to the manifest path.
  Future<PlacedAsset> placeFile({
    required WorkPlan plan,
    required PlannedAsset asset,
    required String sourceAbsPath,
  }) async {
    final src = File(sourceAbsPath);
    if (!await src.exists()) {
      throw WorkPlanServiceException('Source file does not exist: $sourceAbsPath');
    }
    final ext = _extOf(sourceAbsPath);
    if (!_imageExts.contains(ext)) {
      throw WorkPlanServiceException('"$sourceAbsPath" is not an image file.');
    }
    final bytes = await src.readAsBytes();
    return placeBytes(plan: plan, asset: asset, bytes: bytes, sourceExtension: ext);
  }

  /// Writes [bytes] to the manifest path. Generated bytes are PNG: a manifest
  /// path with a non-PNG-compatible extension is written as `.png` instead.
  Future<PlacedAsset> placeBytes({
    required WorkPlan plan,
    required PlannedAsset asset,
    required Uint8List bytes,
    String sourceExtension = '.png',
  }) async {
    final root = await effectiveRoot(plan);
    final targetExt = _extOf(asset.path);

    var relPath = asset.path;
    var changed = false;
    if (sourceExtension == '.png' && !_pngCompatible.contains(targetExt)) {
      relPath = _replaceExt(asset.path, '.png');
      changed = true;
    } else if (sourceExtension != '.png' && targetExt != sourceExtension) {
      relPath = _replaceExt(asset.path, sourceExtension);
      changed = true;
    }

    final abs = _resolveTarget(root, relPath);
    final file = File(abs);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);

    var current = (await WorkPlanStore.instance.load(plan.projectRoot, plan.id)) ?? plan;
    current = current.setAssetTaskDone(asset, true).addHistory(
          'asset',
          summary:
              'Asset placed: $relPath${changed ? ' (extension differs from manifest path ${asset.path})' : ''}',
        );
    await WorkPlanStore.instance.save(current);

    return PlacedAsset(relPath: relPath, absPath: abs, extensionChanged: changed);
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  String _resolveTarget(String root, String relPath) {
    var rel = PersistantFileHelper.sanitizeRelativePath(relPath.replaceAll('\\', '/'));
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    if (rel.isEmpty) throw WorkPlanServiceException('Empty asset path.');
    if (rel.split('/').any((s) => s == '..' || s == '.')) {
      throw WorkPlanServiceException('Asset path "$relPath" contains traversal segments.');
    }
    if (!_imageExts.contains(_extOf(rel))) {
      throw WorkPlanServiceException('Asset path "$relPath" has no image extension.');
    }
    final abs = _norm('$root/$rel');
    if (!abs.startsWith('$root/')) {
      throw WorkPlanServiceException('Asset path "$relPath" resolves outside the project root.');
    }
    return abs;
  }

  static String _extOf(String path) {
    final n = path.replaceAll('\\', '/');
    final name = n.substring(n.lastIndexOf('/') + 1).toLowerCase();
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot);
  }

  static String _replaceExt(String path, String ext) {
    final dot = path.lastIndexOf('.');
    final slash = path.lastIndexOf('/');
    if (dot <= slash) return '$path$ext';
    return '${path.substring(0, dot)}$ext';
  }

  static String _norm(String p) {
    var s = p.replaceAll('\\', '/').trim();
    while (s.endsWith('/') && s.length > 1) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}

class PlacedAsset {
  final String relPath;
  final String absPath;
  final bool extensionChanged;

  const PlacedAsset({required this.relPath, required this.absPath, required this.extensionChanged});
}
