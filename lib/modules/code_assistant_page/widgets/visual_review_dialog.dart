import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'package:flutter/material.dart';

class VisualReviewDialog extends StatefulWidget {
  const VisualReviewDialog({super.key});

  static Future<List<ContextImage>> show(BuildContext context) async {
    final result = await showDialog<List<ContextImage>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const VisualReviewDialog(),
    );
    return result ?? [];
  }

  @override
  State<VisualReviewDialog> createState() => _VisualReviewDialogState();
}

class _VisualReviewDialogState extends State<VisualReviewDialog> {
  final List<ContextImage> _images = [];

  void _addImages(List<String> paths) async {
    for (var p in paths) {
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
                'Visual Review',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'The implementation loop is paused for a visual check. You can add screenshots of the current state to help the AI review the changes against acceptance criteria. These images are used only for this review step.',
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: ContextImagesSelector(
                    images: _images,
                    onAddImages: _addImages,
                    onRemoveImage: (index) => setState(() => _images.removeAt(index)),
                    onClearAll: () => setState(() => _images.clear()),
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
                    onPressed: () => Navigator.of(context).pop(<ContextImage>[]),
                    child: const Text('Skip (No extra images)'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(_images),
                    icon: const Icon(Icons.check),
                    label: const Text('Continue to Review'),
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
//TODO Update `VisualReviewDialog` constructor to accept `List<ContextImage> initialImages`.
