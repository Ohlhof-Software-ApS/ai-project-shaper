import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// Basic, scrollable code viewer for Dart (or any text-based) files.
///
/// Public API:
/// - [controller]: optional external ScrollController to use.
/// - [showScrollbar]: when true, the widget renders its own Scrollbar around the scrollable.
///   Defaults to false so a parent viewer can provide a consistent Scrollbar.
class CodeTextView extends StatelessWidget {
  const CodeTextView({super.key, required this.text, this.controller, this.showScrollbar = false});

  final String text;
  final ScrollController? controller;
  final bool showScrollbar;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          fontFeatures: const [FontFeature.tabularFigures()],
          height: 1.35,
        );

    final scroll = SingleChildScrollView(
      controller: controller,
      primary: controller == null, // if external controller is provided, do not be primary
      padding: const EdgeInsets.all(16),
      child: SelectableText(text, style: style),
    );

    final constrained = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 800),
      child: showScrollbar
          ? Scrollbar(
              controller: controller,
              child: scroll,
            )
          : scroll,
    );

    return constrained;
  }
}
