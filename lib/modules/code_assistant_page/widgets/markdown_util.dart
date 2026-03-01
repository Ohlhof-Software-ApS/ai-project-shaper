import 'package:flutter/material.dart';
import 'package:markdown_widget/config/all.dart';

class MarkdownRender extends StatelessWidget {
  final String markdown;
  final EdgeInsetsGeometry? padding;

  const MarkdownRender({super.key, required this.markdown, this.padding});

  @override
  Widget build(BuildContext context) {
    final widgets = MarkdownGenerator().buildWidgets(markdown);
    return Padding(
      padding: padding ?? const EdgeInsets.all(0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widgets,
      ),
    );
  }
}
