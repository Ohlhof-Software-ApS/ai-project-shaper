import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown_widget/config/all.dart';
import 'package:markdown_widget/widget/blocks/leaf/code_block.dart';

class MarkdownRender extends StatelessWidget {
  final String markdown;
  final EdgeInsetsGeometry? padding;

  const MarkdownRender({super.key, required this.markdown, this.padding});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseConfig = isDark ? MarkdownConfig.darkConfig : MarkdownConfig.defaultConfig;

    // Custom code block wrapper callback using arrow syntax
    final codeWrapper = (Widget child, String text, String language) => CodeWrapperWidget(
          child: child,
          text: text,
          language: language,
        );

    // Instantiate generator without config parameter (as per v2.x API)
    final generator = MarkdownGenerator();

    // Pass the base config overrides directly into the buildWidgets call
    final widgets = generator.buildWidgets(
      markdown,
      config: baseConfig.copy(configs: [
        isDark ? PreConfig.darkConfig.copy(wrapper: codeWrapper) : PreConfig().copy(wrapper: codeWrapper)
      ]),
    );

    return Padding(
      padding: padding ?? const EdgeInsets.all(0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widgets,
      ),
    );
  }
}

class CodeWrapperWidget extends StatefulWidget {
  final Widget child;
  final String text;
  final String language;

  const CodeWrapperWidget({
    super.key,
    required this.child,
    required this.text,
    required this.language,
  });

  @override
  State<CodeWrapperWidget> createState() => _CodeWrapperWidgetState();
}

class _CodeWrapperWidgetState extends State<CodeWrapperWidget> {
  bool _copied = false;

  void _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (mounted) {
      setState(() => _copied = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Copied ${widget.language.isNotEmpty ? widget.language : "code"} section to clipboard',
          ),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
          width: 250,
        ),
      );
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _copied = false);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasLanguage = widget.language.trim().isNotEmpty;

    return Stack(
      children: [
        // The original styled code block widget from markdown_widget
        widget.child,
        // Overlay controls in the top-right corner
        Positioned(
          top: 8,
          right: 8,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasLanguage)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    widget.language.toLowerCase(),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: _copy,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white10),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check : Icons.copy,
                          size: 13,
                          color: _copied ? Colors.greenAccent : Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'Copied' : 'Copy',
                          style: TextStyle(
                            color: _copied ? Colors.greenAccent : Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
