import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemini payload maps one text part per attached file and supports history turns', () {
    final payload = GeminiRequestPayload(
      instructions: 'test',
      inputText: '//PLAN Do work',
      properties: [StringPropery('result')],
      projectFiles: const [
        ProjectFile(filePath: 'lib/a.dart', content: 'class A {}'),
        ProjectFile(filePath: 'lib/b.dart', content: 'class B {}'),
      ],
      contextSections: const ['## TESTS SNAPSHOT\nnone'],
      conversationHistory: const [
        {
          'role': 'assistant',
          'content': [
            {'type': 'input_text', 'text': 'history'}
          ]
        }
      ],
    ).toJson();

    final contents = (payload['contents'] as List).cast<Map<String, dynamic>>();
    expect(contents.length, equals(2));

    final parts = (contents.last['parts'] as List).cast<Map<String, dynamic>>();
    final fileParts =
        parts.where((p) => ((p['text'] ?? '').toString().contains('//beginning of new file. file name:'))).length;
    expect(fileParts, equals(2));
  });
}
