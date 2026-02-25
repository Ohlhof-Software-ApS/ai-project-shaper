import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test_helpers/fake_clients.dart';

void main() {
  ProjectSnapshotContext buildSnapshot() {
    return ProjectSnapshotContext(
      coreFiles: const [
        ProjectFile(filePath: '/tmp/project/lib/a.dart', content: 'class A {}'),
        ProjectFile(filePath: '/tmp/project/lib/b.dart', content: 'class B {}'),
      ],
      testsSnapshot: '//beginning of new file. file name: /tmp/project/test/a_test.dart',
      assetsSnapshot: '- assets/a.png',
      note: 'snapshot note',
    );
  }

  int fileEntryCount(List<dynamic> entries) {
    return entries
        .where((e) => ((e as Map)['text'] ?? '').toString().contains('//beginning of new file. file name:'))
        .length;
  }

  bool hasSection(List<dynamic> entries, String heading) {
    return entries.any((e) => ((e as Map)['text'] ?? '').toString().contains(heading));
  }

  group('OpenAI structured payload mapping', () {
    test('planImplementation includes per-file entries, sections, and conversation history', () async {
      final client = RecordingHttpClient(responses: [
        FakeResponseBuilders.openAiResponse(
          FakeResponseBuilders.planResult(
            tasks: const ['Task 1'],
            fileNames: const ['lib/a.dart'],
            acceptanceCriteria: const ['AC1'],
          ),
        ),
      ]);

      final ds = OpenAiDataSource(apiKey: 'test-key', httpClient: client);
      final historyJson = jsonEncode([
        {'label': 'user prompt', 'content': 'hello'},
        {'label': 'ai answer', 'content': 'hi'},
      ]);

      await ds.planImplementation(
        '//PLAN Implement feature X',
        projectSnapshotContext: buildSnapshot(),
        conversationHistoryJson: historyJson,
      );

      final body = client.calls.single.jsonBody;
      final input = (body['input'] as List).cast<Map<String, dynamic>>();

      expect(input.length, greaterThan(1));
      expect(input.first['role'], equals('user'));
      expect(input.any((m) => m['role'] == 'assistant'), isTrue);

      final finalUser = input.last;
      final content = (finalUser['content'] as List).cast<Map<String, dynamic>>();

      expect(fileEntryCount(content), equals(2));
      expect(hasSection(content, '## PROJECT SNAPSHOT NOTE'), isTrue);
      expect(hasSection(content, '## TESTS SNAPSHOT'), isTrue);
      expect(hasSection(content, '## ASSETS LIST'), isTrue);
      expect(hasSection(content, '## PLAN REQUEST'), isTrue);
    });

    test('non-plan structured calls include files/sections but no conversation history', () async {
      final client = RecordingHttpClient(responses: [
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.updateResult()), // continueCode
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.reviewResult()), // reviewImplementation
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.reviewResult()), // reviewTests
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.updateResult()), // implementTests
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.planResult()), // planQaUpdates
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.reviewResult()), // reviewTestImplementation
      ]);

      final ds = OpenAiDataSource(apiKey: 'test-key', httpClient: client);
      final snapshot = buildSnapshot();

      await ds.continueCode('Continue work', projectSnapshotContext: snapshot);
      await ds.reviewImplementation(
        input: 'Review work',
        acceptanceCriteria: 'AC1',
        projectSnapshotContext: snapshot,
      );
      await ds.reviewTests('Review tests', 'QA rules', projectSnapshotContext: snapshot);
      await ds.implementTests('Implement tests', projectSnapshotContext: snapshot);
      await ds.planQaUpdates('Plan QA', 'QA rules', projectSnapshotContext: snapshot);
      await ds.reviewTestImplementation('Review QA', 'AC-QA', projectSnapshotContext: snapshot);

      expect(client.calls.length, equals(6));

      for (final call in client.calls) {
        final body = call.jsonBody;
        final input = (body['input'] as List).cast<Map<String, dynamic>>();

        // non-plan calls must not include conversation history messages
        expect(input.length, equals(1));

        final finalUser = input.last;
        final content = (finalUser['content'] as List).cast<Map<String, dynamic>>();

        expect(fileEntryCount(content), equals(2));
        expect(hasSection(content, '## PROJECT SNAPSHOT NOTE'), isTrue);
        expect(hasSection(content, '## TESTS SNAPSHOT'), isTrue);
        expect(hasSection(content, '## ASSETS LIST'), isTrue);
      }
    });

    test('null structured context safely falls back to valid payload shape', () async {
      final client = RecordingHttpClient(responses: [
        FakeResponseBuilders.openAiResponse(FakeResponseBuilders.updateResult()),
      ]);
      final ds = OpenAiDataSource(apiKey: 'test-key', httpClient: client);

      await ds.continueCode('//beginning of new file. file name: lib/main.dart\n\nvoid main() {}');

      final body = client.calls.single.jsonBody;
      final input = (body['input'] as List).cast<Map<String, dynamic>>();
      expect(input.length, equals(1));

      final content = (input.single['content'] as List).cast<Map<String, dynamic>>();
      expect(content.isNotEmpty, isTrue);
      expect(fileEntryCount(content), greaterThanOrEqualTo(1));
    });
  });
}
