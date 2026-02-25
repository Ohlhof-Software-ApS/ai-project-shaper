import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:http/http.dart' as http;

class RecordedHttpRequest {
  final Uri uri;
  final Map<String, String> headers;
  final String body;

  const RecordedHttpRequest({
    required this.uri,
    required this.headers,
    required this.body,
  });

  Map<String, dynamic> get jsonBody => jsonDecode(body) as Map<String, dynamic>;
}

class RecordingHttpClient extends http.BaseClient {
  final List<RecordedHttpRequest> calls = <RecordedHttpRequest>[];
  final Queue<http.Response> _responses;

  RecordingHttpClient({List<http.Response>? responses})
      : _responses = Queue<http.Response>.from(responses ?? const <http.Response>[]);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    String body = '';
    if (request is http.Request) {
      body = request.body;
    }

    calls.add(RecordedHttpRequest(
      uri: request.url,
      headers: Map<String, String>.from(request.headers),
      body: body,
    ));

    final response = _responses.isNotEmpty
        ? _responses.removeFirst()
        : http.Response(
            jsonEncode(FakeResponseBuilders.openAiEnvelope(FakeResponseBuilders.simpleTextResult())),
            200,
            headers: const {'content-type': 'application/json'},
          );

    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
      request: request,
    );
  }
}

class RecordedGeminiCall {
  final String model;
  final Map<String, dynamic> payload;

  const RecordedGeminiCall({required this.model, required this.payload});
}

class RecordingGeminiApiClient extends GeminiApiClient {
  final List<RecordedGeminiCall> calls = <RecordedGeminiCall>[];
  final Queue<Map<String, dynamic>> _responses;

  RecordingGeminiApiClient({List<Map<String, dynamic>>? responses})
      : _responses = Queue<Map<String, dynamic>>.from(responses ?? const <Map<String, dynamic>>[]),
        super(apiKey: 'test-key');

  @override
  Future<Map<String, dynamic>> generateContent({
    required String model,
    required Map<String, dynamic> payload,
  }) async {
    calls.add(RecordedGeminiCall(model: model, payload: payload));
    if (_responses.isNotEmpty) return _responses.removeFirst();
    return FakeResponseBuilders.geminiEnvelope(FakeResponseBuilders.simpleTextResult());
  }
}

class FakeResponseBuilders {
  FakeResponseBuilders._();

  static Map<String, dynamic> openAiEnvelope(Map<String, dynamic> jsonPayload) {
    return {
      'output': [
        {
          'content': [
            {'json': jsonPayload}
          ]
        }
      ]
    };
  }

  static Map<String, dynamic> geminiEnvelope(Map<String, dynamic> jsonPayload) {
    return {
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': jsonEncode(jsonPayload)}
            ]
          }
        }
      ]
    };
  }

  static http.Response openAiResponse(Map<String, dynamic> jsonPayload) {
    return http.Response(
      jsonEncode(openAiEnvelope(jsonPayload)),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }

  static Map<String, dynamic> planResult({
    List<String>? tasks,
    List<String>? fileNames,
    List<String>? acceptanceCriteria,
    String result = 'plan result',
    String commitMessage = 'plan',
  }) {
    return {
      'result': result,
      'tasks': tasks ?? const <String>[],
      'fileNameToAddTheTaskTo': fileNames ?? const <String>[],
      'acceptanceCriteria': acceptanceCriteria ?? const <String>[],
      'commit_message': commitMessage,
    };
  }

  static Map<String, dynamic> reviewResult({
    List<String>? tasks,
    List<String>? fileNames,
    String result = 'review result',
    String commitMessage = 'review',
  }) {
    return {
      'result': result,
      'tasks': tasks ?? const <String>[],
      'fileNameToAddTheTaskTo': fileNames ?? const <String>[],
      'commit_message': commitMessage,
    };
  }

  static Map<String, dynamic> updateResult({
    List<Map<String, dynamic>>? files,
    List<Map<String, dynamic>>? imageAssets,
    String commitMessage = 'update',
  }) {
    return {
      'files': files ?? const <Map<String, dynamic>>[],
      'imageAssets': imageAssets ?? const <Map<String, dynamic>>[],
      'commit_message': commitMessage,
    };
  }

  static Map<String, dynamic> simpleTextResult({
    String content = 'ok',
    String commitMessage = 'text',
  }) {
    return {
      'content': content,
      'commit_message': commitMessage,
    };
  }
}
