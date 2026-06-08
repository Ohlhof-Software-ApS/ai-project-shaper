import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'package:flutter/material.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/latest_screenshot_button.dart';

class VisualReviewDialog extends StatefulWidget {
  final List<ContextImage> initialImages;

  const VisualReviewDialog({super.key, this.initialImages = const []});

  static Future<List<ContextImage>?> show(BuildContext context, {List<ContextImage>? initialImages}) async {
    final result = await showDialog<List<ContextImage>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => VisualReviewDialog(initialImages: initialImages ?? []),
    );
    return result;
  }

  @override
  State<VisualReviewDialog> createState() => _VisualReviewDialogState();
}

class _VisualReviewDialogState extends State<VisualReviewDialog> {
  late List<ContextImage> _images;

  @override
  void initState() {
    super.initState();
    _images = widget.initialImages.map((e) => e.copyWith()).toList();
  }

  void _addImages(List<String> paths) async {
    for (var p in paths) {
      if (_images.length >= 16) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Maximum 10 images allowed.')),
          );
        }
        break;
      }

      try {
        final file = File(p);
        if (await file.exists()) {
          final id = DateTime.now().microsecondsSinceEpoch.toString();
          String mime = 'image/png';
          final lower = p.toLowerCase();
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
          if (lower.endsWith('.webp')) mime = 'image/webp';

          setState(() {
            _images.add(ContextImage(
              id: id,
              path: p,
              base64: null,
              mimeType: mime,
            ));
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add image: $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 800,
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Human Review',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'The implementation loop is paused for a human check. Review the current context images and add screenshots of the current state to help the AI compare changes against acceptance criteria. Changes made here apply only to this review step.',
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: ContextImagesSelector(
                    images: _images,
                    onAddImages: _addImages,
                    onRemoveImage: (index) {
                      ScreenshotMover.moveBackIfScreenshot(_images[index].path);
                      setState(() => _images.removeAt(index));
                    },
                    onClearAll: () {
                      for (var img in _images) {
                        ScreenshotMover.moveBackIfScreenshot(img.path);
                      }
                      setState(() => _images.clear());
                    },
                    onDescriptionChanged: (index, val) {
                      setState(() {
                        _images[index].description = val;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(_images),
                    icon: const Icon(Icons.check),
                    label: const Text('Continue'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
