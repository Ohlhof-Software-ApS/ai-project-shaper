import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemini non-plan payload omits history turns when none are provided', () {
    final payload = GeminiRequestPayload(
      instructions: 'test',
      inputText: 'Continue',
      properties: [StringPropery('result')],
      projectFiles: const [
        ProjectFile(filePath: 'lib/a.dart', content: 'class A {}'),
      ],
      contextSections: const ['## PROJECT SNAPSHOT NOTE\nnote'],
    ).toJson();

    final contents = (payload['contents'] as List).cast<Map<String, dynamic>>();
    expect(contents.length, equals(1));

    final parts = (contents.single['parts'] as List).cast<Map<String, dynamic>>();
    expect(
      parts.any((p) => ((p['text'] ?? '').toString().contains('//beginning of new file. file name: lib/a.dart'))),
      isTrue,
    );
  });
}
