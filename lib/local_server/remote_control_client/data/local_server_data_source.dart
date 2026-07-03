import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../client_models/local_api_payload.dart';
import '../client_models/local_api_responses.dart';

class LocalServerDataSource {
  final String ipAddress;

  LocalServerDataSource({required this.ipAddress});

  String get _baseUrl => 'http://$ipAddress/api';
  String get _wsUrl => 'ws://$ipAddress/api';

  // ==========================================
  // SETTINGS & CONFIG
  // ==========================================

  Future<Map<String, dynamic>> getProviders() async {
    final res = await http.get(Uri.parse('$_baseUrl/settings/providers'));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to fetch providers');
  }

  Future<void> setProviders({String? general, String? image}) async {
    final body = <String, dynamic>{};
    if (general != null) body['general'] = general;
    if (image != null) body['image'] = image;
    await _post('/settings/providers', body);
  }

  // ==========================================
  // READ DATA (Projects & File System)
  // ==========================================

  Future<List<RemoteProject>> getProjects() async {
    final res = await http.get(Uri.parse('$_baseUrl/projects'));
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      return list.map((e) => RemoteProject.fromJson(e)).toList();
    }
    throw Exception('Failed to fetch projects');
  }

  Future<void> selectProject(String path) async {
    await _post('/projects/select', {'path': path});
  }

  Future<List<Map<String, dynamic>>> getConversations() async {
    final res = await http.get(Uri.parse('$_baseUrl/conversations'));
    if (res.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(res.body));
    }
    throw Exception('Failed to fetch conversations');
  }

  Future<Map<String, dynamic>> getJobResult(String jobId) async {
    final res = await http.get(Uri.parse('$_baseUrl/jobs/$jobId/result'));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to fetch job result: ${res.body}');
  }

  Future<List<RemoteFsNode>> getFsList({String? dirPath}) async {
    final uri =
        Uri.parse('$_baseUrl/fs/list').replace(queryParameters: dirPath != null ? {'dir': dirPath} : null);
    final res = await http.get(uri);
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      return list.map((e) => RemoteFsNode.fromJson(e)).toList();
    }
    throw Exception('Failed to fetch file system list');
  }

  Future<RemoteFile> getFsFile(String path) async {
    final uri = Uri.parse('$_baseUrl/fs/file').replace(queryParameters: {'path': path});
    final res = await http.get(uri);
    if (res.statusCode == 200) {
      return RemoteFile.fromJson(jsonDecode(res.body));
    }
    throw Exception('Failed to fetch file content');
  }

  // ==========================================
  // TRIGGER WORKFLOWS
  // ==========================================

  /// General Assistant (No code context attached)
  Future<void> askGenericAssistant({
    required String prompt,
    List<String>? scopeFolderPaths,
    bool useGoogleSearch = false,
    List<RemoteContextImage>? contextImages,
    String? conversationId,
  }) async {
    final payload = LocalApiGenericPayload(
      prompt: prompt,
      attachCode: false,
      scopeFolderPaths: scopeFolderPaths,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      conversationId: conversationId,
    );
    await _post('/workflows/generic', payload.toJson());
  }

  /// Project Discussion (Attaches the whole project context)
  Future<void> projectDiscussion({
    required String prompt,
    List<String>? scopeFolderPaths,
    bool useGoogleSearch = false,
    List<RemoteContextImage>? contextImages,
    String? conversationId,
  }) async {
    final payload = LocalApiGenericPayload(
      prompt: prompt,
      attachCode: true, // Automatically enforced here
      scopeFolderPaths: scopeFolderPaths,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      conversationId: conversationId,
    );
    await _post('/workflows/generic', payload.toJson());
  }

  Future<void> startPlanWorkflow({
    required String prompt,
    String? flowName,
    List<String>? scopeFolderPaths,
    List<RemoteContextImage>? contextImages,
    bool alwaysAutoRun = true,
    bool visualReviewEnabled = false,
  }) async {
    final payload = LocalApiPlanPayload(
      prompt: prompt,
      flowName: flowName,
      scopeFolderPaths: scopeFolderPaths,
      contextImages: contextImages,
      alwaysAutoRun: alwaysAutoRun,
      visualReviewEnabled: visualReviewEnabled,
    );
    await _post('/workflows/plan', payload.toJson());
  }

  Future<void> savePlan({required String targetPath, required String prompt}) async {
    final payload = LocalApiSavePlanPayload(targetPath: targetPath, prompt: prompt);
    await _post('/workflows/save_plan', payload.toJson());
  }

  Future<void> runArtworkPipeline({
    required String prompt,
    List<RemoteContextImage>? contextImages,
    String? aspectRatio,
    String? resolution,
    int? imagesPerScene,
    int? numberOfScenes,
  }) async {
    final payload = LocalApiArtworkPayload(
      prompt: prompt,
      contextImages: contextImages,
      aspectRatio: aspectRatio,
      resolution: resolution,
      imagesPerScene: imagesPerScene,
      numberOfScenes: numberOfScenes,
    );
    await _post('/workflows/artwork', payload.toJson());
  }

  // ==========================================
  // JOB MANAGEMENT & SYNC
  // ==========================================

  Future<void> resolveHumanReview(String jobId, List<RemoteContextImage> images) async {
    await _post('/jobs/$jobId/resolve', {
      'contextImages': images.map((e) => e.toJson()).toList(),
    });
  }

  WebSocketChannel streamJobs() {
    return WebSocketChannel.connect(Uri.parse('$_wsUrl/jobs/stream'));
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    final res = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (res.statusCode >= 400) {
      throw Exception('Request to $path failed with status ${res.statusCode}');
    }
  }
}
//TODO Update the remote data source to remove scope-folder parameters from `askGenericAssistant`, `projectDiscussion`, and `startPlanWorkflow`, and stop sending `scopeFolderPaths` in JSON. Add remote methods for listing/selecting/creating active configs when corresponding local-server endpoints exist. Workflow calls should now rely entirely on the active config selected on the Mac/server.
