//file name: lib/modules/code_assistant_page/ui/code_assistant/growing_multiline_field.dart

import 'package:flutter/material.dart';

/// Multiline TextField that grows with content up to [maxHeight], then scrolls.
class GrowingMultilineField extends StatefulWidget {
  const GrowingMultilineField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    this.minLines = 6,
    this.maxHeight = 480,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final int minLines;
  final double maxHeight;

  @override
  State<GrowingMultilineField> createState() => _GrowingMultilineFieldState();
}

class _GrowingMultilineFieldState extends State<GrowingMultilineField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant GrowingMultilineField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    const fontSize = 14.5;
    const lineHeight = 1.35;
    final base = (widget.minLines * fontSize * lineHeight) + 24;

    return LayoutBuilder(
      builder: (context, constraints) {
        final text = widget.controller.text.isEmpty ? ' ' : widget.controller.text;
        final style = DefaultTextStyle.of(context).style.copyWith(fontSize: fontSize, height: lineHeight);
        final tp = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          maxLines: null,
        )..layout(maxWidth: constraints.maxWidth - 24);

        final h = (tp.size.height + 24).clamp(base, widget.maxHeight);

        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: h, maxHeight: h),
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            minLines: widget.minLines,
            maxLines: 3000,
            decoration: InputDecoration(
              hintText: widget.hintText,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              contentPadding: const EdgeInsets.all(12),
            ),
            style: style,
          ),
        );
      },
    );
  }
}
