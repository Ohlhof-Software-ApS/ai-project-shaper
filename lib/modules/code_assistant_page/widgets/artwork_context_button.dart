import 'package:flutter/material.dart';
import '../models/image_context_settings.dart';
import '../widgets/artwork_context_modal.dart';

class ArtworkContextButton extends StatelessWidget {
  const ArtworkContextButton({super.key, required this.selected, required this.onPressed, this.small = false});

  final ImageContextSettings selected;
  final VoidCallback onPressed;
  final bool small;

  static Future<ImageContextSettings?> showSelector({
    required BuildContext context,
    required ImageContextSettings current,
  }) async {
    return await showArtworkContextSelection(context, current: current);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isNeutral = selected.isNeutral;

    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.palette_outlined, size: small ? 18 : 22),
        if (!small) const SizedBox(width: 8),
        if (!small)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(isNeutral ? 'Artwork context' : selected.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: isNeutral ? FontWeight.w400 : FontWeight.w600)),
          ),
      ],
    );

    return Tooltip(
      message: isNeutral ? 'Select artwork context' : selected.name,
      child: small
          ? IconButton.filledTonal(
              icon: Icon(Icons.palette_outlined, color: cs.onSecondaryContainer),
              style: IconButton.styleFrom(
                backgroundColor: cs.secondaryContainer,
                padding: const EdgeInsets.all(8),
              ),
              onPressed: onPressed,
            )
          : FilledButton.tonal(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              child: child,
            ),
    );
  }
}
