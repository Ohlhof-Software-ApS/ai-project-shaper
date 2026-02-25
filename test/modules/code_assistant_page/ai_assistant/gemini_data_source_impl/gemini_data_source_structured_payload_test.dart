import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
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

  int filePartCount(List<dynamic> parts) {
    return parts
        .where((p) => ((p as Map)['text'] ?? '').toString().contains('//beginning of new file. file name:'))
        .length;
  }

  bool hasSection(List<dynamic> parts, String heading) {
    return parts.any((p) => ((p as Map)['text'] ?? '').toString().contains(heading));
  }

  group('Gemini structured payload mapping', () {
    test('planImplementation includes per-file parts, section parts and history turns', () async {
      final client = RecordingGeminiApiClient(responses: [
        FakeResponseBuilders.geminiEnvelope(
          FakeResponseBuilders.planResult(
            tasks: const ['Task 1'],
            fileNames: const ['lib/a.dart'],
            acceptanceCriteria: const ['AC1'],
          ),
        ),
      ]);

      final ds = GeminiDataSource(apiKey: 'test-key', apiClient: client);
      final historyJson = jsonEncode([
        {'label': 'user prompt', 'content': 'hello'},
        {'label': 'ai answer', 'content': 'hi'},
      ]);

      await ds.planImplementation(
        '//PLAN Implement feature X',
        projectSnapshotContext: buildSnapshot(),
        conversationHistoryJson: historyJson,
      );

      final payload = client.calls.single.payload;
      final contents = (payload['contents'] as List).cast<Map<String, dynamic>>();

      expect(contents.length, greaterThan(1));
      expect(contents.any((m) => m['role'] == 'model'), isTrue);

      final finalUser = contents.last;
      final parts = (finalUser['parts'] as List).cast<Map<String, dynamic>>();

      expect(filePartCount(parts), equals(2));
      expect(hasSection(parts, '## PROJECT SNAPSHOT NOTE'), isTrue);
      expect(hasSection(parts, '## TESTS SNAPSHOT'), isTrue);
      expect(hasSection(parts, '## ASSETS LIST'), isTrue);
      expect(hasSection(parts, '## PLAN REQUEST'), isTrue);
    });

    test('non-plan structured calls include files/sections but omit history turns', () async {
      final client = RecordingGeminiApiClient(responses: [
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.updateResult()), // continueCode
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.reviewResult()), // reviewImplementation
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.reviewResult()), // reviewTests
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.updateResult()), // implementTests
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.planResult()), // planQaUpdates
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.reviewResult()), // reviewTestImplementation
      ]);

      final ds = GeminiDataSource(apiKey: 'test-key', apiClient: client);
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
        final payload = call.payload;
        final contents = (payload['contents'] as List).cast<Map<String, dynamic>>();

        // non-plan calls must not include conversation-history turns
        expect(contents.length, equals(1));

        final parts = (contents.single['parts'] as List).cast<Map<String, dynamic>>();
        expect(filePartCount(parts), equals(2));
        expect(hasSection(parts, '## PROJECT SNAPSHOT NOTE'), isTrue);
        expect(hasSection(parts, '## TESTS SNAPSHOT'), isTrue);
        expect(hasSection(parts, '## ASSETS LIST'), isTrue);
      }
    });

    test('null structured context safely falls back to user input only', () async {
      final client = RecordingGeminiApiClient(responses: [
        FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.updateResult()),
      ]);
      final ds = GeminiDataSource(apiKey: 'test-key', apiClient: client);

      await ds.continueCode('//beginning of new file. file name: lib/main.dart\n\nvoid main() {}');

      final payload = client.calls.single.payload;
      final contents = (payload['contents'] as List).cast<Map<String, dynamic>>();
      expect(contents.length, equals(1));

      final parts = (contents.single['parts'] as List).cast<Map<String, dynamic>>();
      expect(parts.isNotEmpty, isTrue);
      expect(filePartCount(parts), greaterThanOrEqualTo(1));
    });
  });
}
