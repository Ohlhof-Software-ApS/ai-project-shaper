import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('OpenAI plan payload maps one input entry per attached file and includes history', () {
    final payload = CreateImplementationPlanRequestPayload(
      input: '//PLAN Build feature',
      projectFiles: const [
        ProjectFile(filePath: 'lib/a.dart', content: 'class A {}'),
        ProjectFile(filePath: 'lib/b.dart', content: 'class B {}'),
      ],
      contextSections: const ['## TESTS SNAPSHOT\nnone', '## ASSETS LIST\nnone'],
      conversationHistory: const [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': 'history'}
          ]
        }
      ],
    ).toJson();

    final input = (payload['input'] as List).cast<Map<String, dynamic>>();
    expect(input.length, equals(2));

    final content = (input.last['content'] as List).cast<Map<String, dynamic>>();
    final fileEntries = content
        .where((c) => (c['text'] as String).contains('//beginning of new file. file name:'))
        .length;
    expect(fileEntries, equals(2));
  });
}
