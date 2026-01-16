import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:flutter/material.dart';
import 'dart:io' as io;

class ContextImagesSelector extends StatefulWidget {
  final List<ContextImage> images;
  final Function(List<String>) onAddImages;
  final Function(int) onRemoveImage;
  final Function() onClearAll;
  final Function(int, String) onDescriptionChanged;

  const ContextImagesSelector({
    super.key,
    required this.images,
    required this.onAddImages,
    required this.onRemoveImage,
    required this.onClearAll,
    required this.onDescriptionChanged,
  });

  @override
  State<ContextImagesSelector> createState() => _ContextImagesSelectorState();
}

class _ContextImagesSelectorState extends State<ContextImagesSelector> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text('Context Images', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(width: 8),
            if (widget.images.isNotEmpty)
              TextButton.icon(
                onPressed: widget.onClearAll,
                icon: const Icon(Icons.clear_all, size: 16),
                label: const Text('Clear all'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            const Spacer(),
            SizedBox(
              height: 32,
              child: EditorFilePickerButton(
                label: 'Add Image',
                iconData: Icons.add_photo_alternate_outlined,
                onFilesPicked: (files) {
                  // Filter for images
                  final images = files.where((f) {
                    final l = f.toLowerCase();
                    return l.endsWith('.png') ||
                        l.endsWith('.jpg') ||
                        l.endsWith('.jpeg') ||
                        l.endsWith('.webp');
                  }).toList();
                  if (images.isNotEmpty) {
                    widget.onAddImages(images);
                  }
                },
              ),
            ),
          ],
        ),
        if (widget.images.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(8),
              itemCount: widget.images.length,
              separatorBuilder: (_, __) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final img = widget.images[index];
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Thumbnail
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        width: 60,
                        height: 60,
                        color: Colors.black12,
                        child: Image.file(
                          io.File(img.path),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Description input
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            img.path.split('/').last,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            controller: TextEditingController(text: img.description)
                              ..selection =
                                  TextSelection.fromPosition(TextPosition(offset: img.description.length)),
                            onChanged: (val) => widget.onDescriptionChanged(index, val),
                            decoration: const InputDecoration(
                              labelText: 'Description (context info)',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              border: OutlineInputBorder(),
                            ),
                            style: const TextStyle(fontSize: 13),
                            maxLines: 2,
                            minLines: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => widget.onRemoveImage(index),
                      tooltip: 'Remove image',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
//TODO Refactor `ContextImagesSelector` to use a dedicated `_ContextImageTile` StatefulWidget for list items. This tile must hold its own `TextEditingController` to prevent cursor jumping issues during updates. Use `ValueKey(image.id)` for the tiles in the `ListView` to ensure correct state retention.
