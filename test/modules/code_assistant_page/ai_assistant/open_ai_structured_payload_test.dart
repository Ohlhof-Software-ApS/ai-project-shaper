import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('OpenAI non-plan payload keeps structured entries without conversation history by default', () {
    final payload = ContinueCodingRequestPayload(
      input: 'Continue',
      projectFiles: const [
        ProjectFile(filePath: 'lib/a.dart', content: 'class A {}'),
      ],
      contextSections: const ['## PROJECT SNAPSHOT NOTE\nnote'],
    ).toJson();

    final input = (payload['input'] as List).cast<Map<String, dynamic>>();
    expect(input.length, equals(1));

    final content = (input.single['content'] as List).cast<Map<String, dynamic>>();
    expect(
      content.any((c) => (c['text'] as String).contains('//beginning of new file. file name: lib/a.dart')),
      isTrue,
    );
  });
}
