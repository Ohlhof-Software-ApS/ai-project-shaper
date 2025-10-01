import 'dart:io';

import 'package:ai_project_shaper/ai_output/202510011304/lib/features/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/main.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_update_result.dart';
import 'package:ai_project_shaper/project_planning/generated/ai_data_source_2.dart';
import 'package:ai_project_shaper/project_planning/generated/openai_data_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// import 'package:ai_project_shaper/ai_output/202509291948/original_updated.dart' as ai;
// import 'package:ai_project_shaper/ai_output/202509301702/code.dart' as ai_2;
import 'package:ai_project_shaper/ai_output/202509301859_used/code.dart' as ai_3;

/// Page: prompt input + "Generate code" button beside it; shows copy buttons when done.
class AiCodeAssistantPage extends StatefulWidget {
  /// Provide your async code generator. It receives the prompt and returns two strings.
  ///
  /// Replace the default with your implementation, or keep this and implement inside `_generateCode`.
  const AiCodeAssistantPage({
    super.key,
    this.onGenerateUi = _uiGenerator,
    this.onGenerateFunctionality = _functionalityGenerator,
    this.onGenerateRefactoring = _refactoringGenerator,
    this.onGenerateUpdatedCode = _updateCodeGenerator,
    this.onGenerateAllInOne = _allInOneCodeGenerator,
  });

  final Future<CodeResult> Function(String prompt) onGenerateUi;
  final Future<CodeResult> Function(String prompt) onGenerateFunctionality;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateRefactoring;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateUpdatedCode;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateAllInOne;

  static Future<CodeResult> _uiGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeUi(prompt);
    return result;
  }

  static Future<CodeResult> _functionalityGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeFunctionality(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _refactoringGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.askForRefactoring(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _updateCodeGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.continueCode(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneCodeGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeAllInOne(prompt);
    return result;
  }

  @override
  State<AiCodeAssistantPage> createState() => _AiCodeAssistantPageState();
}

class _AiCodeAssistantPageState extends State<AiCodeAssistantPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  bool _isGenerating = false;
  CodeResult? _result;

  /// Call this from the button. Wire to your backend if you prefer doing it here.
  Future<void> _generateUi(String prompt) async {
    setState(() {
      _isGenerating = true;
      _result = null;
    });
    try {
      final res = await widget.onGenerateUi(prompt);
      await res.saveToDisk();
      if (!mounted) return;
      setState(() => _result = res);
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateAllInOne(String prompt) async {
    setState(() {
      _isGenerating = true;
      _result = null;
    });
    try {
      final res = await widget.onGenerateAllInOne(prompt);
      await res.saveToDisk();
      if (!mounted) return;
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateFunctionality(String prompt) async {
    setState(() {
      _isGenerating = true;
      _result = null;
    });
    try {
      final res = await widget.onGenerateFunctionality(prompt);
      await res.saveToDisk();
      if (!mounted) return;
      setState(() => _result = res);
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateRefactoring(String prompt) async {
    setState(() {
      _isGenerating = true;
    });
    try {
      final res = await widget.onGenerateRefactoring(prompt);
      await res.saveToDisk();
      if (!mounted) return;
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateUpdatedCode(String input) async {
    setState(() {
      _isGenerating = true;
    });
    try {
      final res = await widget.onGenerateUpdatedCode(input);
      await res.saveToDisk();
      if (!mounted) return;
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Flutter Code Assistant')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _GrowingMultilineField(
                          controller: _controller,
                          focusNode: _focusNode,
                          hintText: 'Describe the Flutter page/class/widget you want generated…',
                          minLines: 8,
                          maxHeight: 380,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 200,
                        child: Column(
                          children: [
                            const Spacer(),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Generate All in One'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        final p = _controller.text.trim();
                                        if (p.isNotEmpty) _generateAllInOne(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Generate UI'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        final p = _controller.text.trim();
                                        if (p.isNotEmpty) _generateUi(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Generate functionality'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        final p = _controller.text.trim();
                                        if (p.isNotEmpty) _generateFunctionality(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Ask for Refactoring'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        final p = _controller.text.trim();
                                        if (p.isNotEmpty) _generateRefactoring(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Continue implementation'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        final p = _controller.text.trim();
                                        if (p.isNotEmpty) _generateUpdatedCode(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: _isGenerating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome),
                                label: Text(_isGenerating ? 'Generating code…' : 'Continue Files'),
                                onPressed: _isGenerating
                                    ? null
                                    : () {
                                        // if (p.isNotEmpty) _generateUpdatedCode(p);
                                      },
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            EditorFilePickerButton(
                              onFilesPicked: (List<String> filePaths) async {
                                String generatedPrompt = '';

                                print(filePaths);
                                for (final filePath in filePaths) {
                                  final file = File(filePath);
                                  final content = await file.readAsString();
                                  generatedPrompt += '//BEGINNING OF NEW FILE :\n//filePath: $filePath'
                                      '\n\n'
                                      '$content'
                                      '\n\n//END OF FILE/n/n';
                                }
                                _generateUpdatedCode(generatedPrompt);
                              },
                              isGenerating: _isGenerating,
                            )
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_result != null)
              _CopyResultsBar(
                result: _result!,
                onCopy: (label, text) async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$label copied to clipboard')),
                    );
                  }
                },
              ),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (cotext) => Scaffold(appBar: AppBar(), body: ai_3.ProjectPlanningPage()),
                ),
              ),
              icon: const Icon(Icons.arrow_forward_ios),
              label: const Text('To test page'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Multiline TextField that grows with content up to [maxHeight], then scrolls.
class _GrowingMultilineField extends StatefulWidget {
  const _GrowingMultilineField({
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
  State<_GrowingMultilineField> createState() => _GrowingMultilineFieldState();
}

class _GrowingMultilineFieldState extends State<_GrowingMultilineField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant _GrowingMultilineField oldWidget) {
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

/// Compact bar with two "Result" copy buttons. No third-party packages needed.
class _CopyResultsBar extends StatelessWidget {
  const _CopyResultsBar({
    required this.result,
    required this.onCopy,
  });

  final CodeResult result;
  final Future<void> Function(String label, String text) onCopy;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            OutlinedButton.icon(
              onPressed: () => onCopy('code', result.code),
              icon: const Icon(Icons.copy_all),
              label: const Text('Copy code'),
            ),
            OutlinedButton.icon(
              onPressed: () => onCopy('new prompt', result.reprompt),
              icon: const Icon(Icons.copy_all),
              label: const Text('Copy new prompt'),
            ),
          ],
        ),
      ),
    );
  }
}
