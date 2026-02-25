import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int _fileMarkerCountFromOpenAi(Map<String, dynamic> body) {
    final input = (body['input'] as List).cast<Map<String, dynamic>>();
    final content = (input.last['content'] as List).cast<Map<String, dynamic>>();
    return content
        .where((item) => ((item['text'] ?? '').toString().contains('//beginning of new file. file name:')))
        .length;
  }

  int _fileMarkerCountFromGemini(Map<String, dynamic> body) {
    final contents = (body['contents'] as List).cast<Map<String, dynamic>>();
    final parts = (contents.last['parts'] as List).cast<Map<String, dynamic>>();
    return parts
        .where((item) => ((item['text'] ?? '').toString().contains('//beginning of new file. file name:')))
        .length;
  }

  test('structured builder output is deterministic and sorted', () {
    final snapshot = ProjectSnapshotContext(
      coreFiles: const [
        ProjectFile(filePath: '/tmp/project/lib/z.dart', content: 'class Z {}'),
        ProjectFile(filePath: '/tmp/project/lib/a.dart', content: 'class A {}'),
      ],
      testsSnapshot: 'tests snapshot',
      assetsSnapshot: 'assets snapshot',
      note: 'snapshot note',
    );

    final historyJson = jsonEncode([
      {'label': 'user prompt', 'content': 'hello'},
      {'label': 'ai answer', 'content': 'hi'},
    ]);

    final first = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: snapshot,
      conversationHistoryJson: historyJson,
      allowConversationHistory: true,
    );
    final second = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: snapshot,
      conversationHistoryJson: historyJson,
      allowConversationHistory: true,
    );

    final firstJson = jsonEncode({
      'files': first.projectFiles?.map((f) => {'path': f.filePath, 'content': f.content}).toList(),
      'sections': first.contextSections,
      'history': first.conversationHistory,
    });
    final secondJson = jsonEncode({
      'files': second.projectFiles?.map((f) => {'path': f.filePath, 'content': f.content}).toList(),
      'sections': second.contextSections,
      'history': second.conversationHistory,
    });

    expect(firstJson, equals(secondJson));
    expect(first.projectFiles!.first.filePath, equals('/tmp/project/lib/a.dart'));
    expect(first.projectFiles!.last.filePath, equals('/tmp/project/lib/z.dart'));
  });

  test('OpenAI and Gemini payloads map the same structured context into deterministic per-file entries', () {
    final snapshot = ProjectSnapshotContext(
      coreFiles: const [
        ProjectFile(filePath: '/tmp/project/lib/b.dart', content: 'class B {}'),
        ProjectFile(filePath: '/tmp/project/lib/a.dart', content: 'class A {}'),
      ],
      testsSnapshot: 'tests snapshot',
      assetsSnapshot: 'assets snapshot',
      note: 'snapshot note',
    );

    final built = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: snapshot,
      conversationHistoryJson: jsonEncode([
        {'label': 'user prompt', 'content': 'hello'}
      ]),
      allowConversationHistory: true,
    );

    final openAiPayload = ContinueCodingRequestPayload(
      input: 'Continue',
      projectFiles: built.projectFiles,
      contextSections: built.contextSections,
      conversationHistory: built.conversationHistory,
    ).toJson();

    final geminiPayload = GeminiRequestPayload(
      instructions: 'test',
      inputText: 'Continue',
      properties: [StringPropery('content')],
      projectFiles: built.projectFiles,
      contextSections: built.contextSections,
      conversationHistory: built.conversationHistory,
    ).toJson();

    final openAiFileEntries = _fileMarkerCountFromOpenAi(openAiPayload);
    final geminiFileEntries = _fileMarkerCountFromGemini(geminiPayload);

    expect(openAiFileEntries, equals(2));
    expect(geminiFileEntries, equals(2));

    final openAiContent =
        ((openAiPayload['input'] as List).last as Map<String, dynamic>)['content'] as List<dynamic>;
    final geminiParts =
        ((geminiPayload['contents'] as List).last as Map<String, dynamic>)['parts'] as List<dynamic>;

    expect(openAiContent.any((e) => (e['text'] as String).contains('## PROJECT SNAPSHOT NOTE')), isTrue);
    expect(openAiContent.any((e) => (e['text'] as String).contains('## TESTS SNAPSHOT')), isTrue);
    expect(openAiContent.any((e) => (e['text'] as String).contains('## ASSETS LIST')), isTrue);

    expect(geminiParts.any((e) => (e['text'] as String).contains('## PROJECT SNAPSHOT NOTE')), isTrue);
    expect(geminiParts.any((e) => (e['text'] as String).contains('## TESTS SNAPSHOT')), isTrue);
    expect(geminiParts.any((e) => (e['text'] as String).contains('## ASSETS LIST')), isTrue);
  });
}
