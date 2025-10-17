import 'package:flutter/material.dart';
import '../data/artwork_presets.dart';
import '../models/image_context_settings.dart';

Future<ImageContextSettings?> showArtworkContextSelection(BuildContext context,
    {required ImageContextSettings current}) async {
  return showModalBottomSheet<ImageContextSettings?>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (ctx) => _ArtworkContextSheet(current: current),
  );
}

class _ArtworkContextSheet extends StatefulWidget {
  const _ArtworkContextSheet({required this.current});
  final ImageContextSettings current;

  @override
  State<_ArtworkContextSheet> createState() => _ArtworkContextSheetState();
}

class _ArtworkContextSheetState extends State<_ArtworkContextSheet> {
  late ImageContextSettings _selection;

  @override
  void initState() {
    super.initState();
    _selection = widget.current;
  }

  @override
  Widget build(BuildContext context) {
    final presets = kArtworkPresets;
    final cs = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.palette_outlined),
                const SizedBox(width: 8),
                Text('Select artwork context', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop<ImageContextSettings?>(widget.current),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop<ImageContextSettings?>(_selection),
                  child: const Text('Apply'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: presets.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: cs.outlineVariant),
                itemBuilder: (context, index) {
                  final preset = presets[index];
                  final selected = preset.id == _selection.id;
                  return InkWell(
                    onTap: () => setState(() => _selection = preset),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Radio<ImageContextSettings>(
                            value: preset,
                            groupValue: _selection,
                            onChanged: (_) => setState(() => _selection = preset),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      preset.name,
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (preset.isNeutral) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: cs.secondaryContainer,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text('Default',
                                            style: TextStyle(
                                                color: cs.onSecondaryContainer, fontSize: 11)),
                                      )
                                    ]
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  preset.description,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                                const SizedBox(height: 10),
                                _ContextPreview(settings: preset),
                                if (selected) ...[
                                  const SizedBox(height: 8),
                                  Text('This context will be combined with your input for image prompts.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: cs.primary)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContextPreview extends StatelessWidget {
  const _ContextPreview({required this.settings});
  final ImageContextSettings settings;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    TextStyle label = Theme.of(context).textTheme.bodySmall!.copyWith(color: cs.onSurfaceVariant);
    TextStyle value = Theme.of(context).textTheme.bodySmall!;

    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 96, child: Text(k, style: label)),
              Expanded(child: Text(v.isEmpty ? '-' : v, style: value)),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        color: cs.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row('Style', settings.style),
          row('Palette', settings.palette),
          row('Mood', settings.mood),
          row('Composition', settings.composition),
          row('Lighting', settings.lighting),
          row('Camera', settings.camera),
          row('Texture', settings.texture),
          if (settings.negative.isNotEmpty) row('Avoid', settings.negative),
        ],
      ),
    );
  }
}
