import 'package:flutter/material.dart';

/// Basic, scrollable code viewer for Dart (or any text-based) files.
class CodeTextView extends StatelessWidget {
  const CodeTextView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          fontFeatures: const [FontFeature.tabularFigures()],
          height: 1.35,
        );

    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 800),
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(text, style: style),
            ),
          ),
        ),
      ),
    );
  }
}
