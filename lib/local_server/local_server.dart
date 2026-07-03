import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:ai_project_shaper/modules/project_selection/project_info.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/datasources/file_system_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/assistant_workflow_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/constants.dart';

class LocalServer {
  LocalServer._internal();
  static final LocalServer instance = LocalServer._internal();

  final List<WebSocketChannel> _clients = [];

  Future<void> start({int port = 8090}) async {
    if (!Platform.isMacOS) return;

    final router = Router();
    const fs = FileSystemDataSourceIo();

    // ==========================================
    // PROJECTS & CONFIG
    // ==========================================
    router.get('/api/projects', (Request request) async {
      final projects = await ProjectService.getProjectsWithSummaries(kAiProjectsFolderPath);
      final jsonList =
          projects.map((p) => {'name': p.name, 'path': p.path, 'summary': p.summaryMarkdown}).toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/projects/select', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);
      final path = data['path'];
      if (path != null) {
        currentGlobalEditorRootPath = path;
        ProjectConfigProvider.setOverrideCoreProjectFolder(path, null);
        return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
      }
      return Response.badRequest();
    });

    // ==========================================
    // SETTINGS / PROVIDERS
    // ==========================================
    router.get('/api/settings/providers', (Request request) {
      final general = AiSourceFactory.effectiveProvider().name;
      final image = AiSourceFactory.effectiveImageProvider().name;
      return Response.ok(jsonEncode({'general': general, 'image': image}),
          headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/settings/providers', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);
      if (data['general'] != null) {
        final provName = data['general'];
        final prov = AiProvider.values.firstWhere((e) => e.name == provName, orElse: () => AiProvider.gemini);
        AiSourceFactory.setPreferredProvider(prov);
      }
      if (data['image'] != null) {
        final provName = data['image'];
        final prov = AiProvider.values.firstWhere((e) => e.name == provName, orElse: () => AiProvider.gemini);
        AiSourceFactory.setImagePreferredProvider(prov);
      }
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    // ==========================================
    // FILE SYSTEM
    // ==========================================
    router.get('/api/fs/list', (Request request) async {
      final dir = request.url.queryParameters['dir'] ?? currentGlobalEditorRootPath;
      final nodes = await fs.listDirectory(dir);
      final jsonList =
          nodes.map((n) => {'name': n.name, 'path': n.path, 'isDirectory': n.isDirectory}).toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    // 1. SAFE FILE SYSTEM READ (Handles Images without crashing)
    router.get('/api/fs/file', (Request request) async {
      final path = request.url.queryParameters['path'];
      if (path == null) return Response.badRequest(body: 'Missing path parameter');

      final node = await fs.getNode(path);
      if (node == null || node.isDirectory) return Response.notFound('File not found');

      final file = File(node.path);
      final lower = file.path.toLowerCase();
      final isImage = lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp');

      // If image, encode to base64 so JSON doesn't crash. Otherwise read text.
      final content = isImage ? base64Encode(await file.readAsBytes()) : await file.readAsString();

      return Response.ok(
          jsonEncode({'name': node.name, 'path': node.path, 'content': content, 'isImage': isImage}),
          headers: {'Content-Type': 'application/json'});
    });

    // ==========================================
    // CONVERSATIONS
    // ==========================================
    router.get('/api/conversations', (Request request) async {
      final convs =
          await ConversationManager.instance.listConversations(rootPath: currentGlobalEditorRootPath);
      final jsonList = convs
          .map((c) => {
                'id': c.id,
                'name': c.name,
                'startedAt': c.startedAt.toIso8601String(),
                'promptCount': c.promptCount,
                'answerCount': c.answerCount,
              })
          .toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    // ==========================================
    // WORKFLOWS
    // ==========================================
    router.post('/api/workflows/generic', (Request request) async {
      final data = jsonDecode(await request.readAsString());
      await AssistantWorkflowService.instance.askGenericAssistantWithParams(
        prompt: data['prompt'] ?? '',
        attachCode: data['attachCode'] ?? false,
        scopeFolderPaths: data['scopeFolderPaths'] != null
            ? List<String>.from(data['scopeFolderPaths'])
            : (data['scopeFolderPath'] != null ? [data['scopeFolderPath']] : null),
        useGoogleSearch: data['useGoogleSearch'] ?? false,
        contextImages: _parseImages(data),
        overrideConversationId: data['conversationId'],
        rootPath: currentGlobalEditorRootPath,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/plan', (Request request) async {
      final data = jsonDecode(await request.readAsString());
      await AssistantWorkflowService.instance.startPlanWorkflow(
        flowName: data['flowName'] ?? 'remote_plan',
        jobPrompt: data['prompt'] ?? '',
        planDataSourceInput: data['prompt'] ?? '',
        rootPath: currentGlobalEditorRootPath,
        scopeFolderPaths: data['scopeFolderPaths'] != null
            ? List<String>.from(data['scopeFolderPaths'])
            : (data['scopeFolderPath'] != null ? [data['scopeFolderPath']] : null),
        applyOverrideSelection: true,
        contextImages: _parseImages(data),
        alwaysAutoRun: data['alwaysAutoRun'] ?? true,
        visualReviewEnabled: data['visualReviewEnabled'] ?? false,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/artwork', (Request request) async {
      final data = jsonDecode(await request.readAsString());
      await AssistantWorkflowService.instance.runArtworkPipeline(
        promptInput: data['prompt'] ?? '',
        contextImages: _parseImages(data),
        imageAspectRatio: data['aspectRatio'] ?? '1:1',
        imageResolution: data['resolution'] ?? '1K',
        imagesPerScene: data['imagesPerScene'] ?? 1,
        numberOfScenes: data['numberOfScenes'] ?? 1,
        rootPath: currentGlobalEditorRootPath,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/save_plan', (Request request) async {
      final data = jsonDecode(await request.readAsString());
      final path = data['targetPath'];
      final prompt = data['prompt'];
      if (path != null && prompt != null) {
        await AssistantWorkflowService.instance.savePlan(targetPath: path, prompt: prompt);
        return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
      }
      return Response.badRequest();
    });

    // ==========================================
    // JOBS & REAL-TIME
    // ==========================================
    router.get('/api/jobs', (Request request) {
      final jsonList = AiCodeJobManager.instance.jobs
          .map((j) => {
                'id': j.id,
                'type': j.type.name,
                'status': j.status.name,
                'prompt': j.prompt,
              })
          .toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/jobs/<id>/resolve', (Request request, String id) async {
      final data = jsonDecode(await request.readAsString());
      final resolvedImages = _parseImages(data);
      GlobalJobStarter.instance.resolvePendingAction(id, resolvedImages.isNotEmpty ? resolvedImages : null);
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.get('/api/jobs/<id>/result', (Request request, String id) {
      try {
        final job = AiCodeJobManager.instance.jobs.firstWhere((j) => j.id == id);
        final res = job.result;
        if (res == null) return Response.notFound('No result yet');

        Map<String, dynamic> out = {'type': res.runtimeType.toString()};
        if (res is SimpleTextResult)
          out['content'] = res.content;
        else if (res is ImageResult)
          out['imagesBase64'] = res.images.map((bytes) => base64Encode(bytes)).toList();
        else if (res is CodePlanResult) {
          out['result'] = res.result;
          out['tasks'] = res.tasks;
        } else if (res is CodeUpdateResult)
          out['files'] = res.files.map((f) => {'fileName': f.fileName, 'code': f.code}).toList();
        else
          out['rawJson'] = res.rawJson;

        return Response.ok(jsonEncode(out), headers: {'Content-Type': 'application/json'});
      } catch (_) {
        return Response.notFound('Job not found');
      }
    });

    router.get('/api/jobs/stream', webSocketHandler((WebSocketChannel webSocket, String? s) {
      _clients.add(webSocket);
      final jsonList = AiCodeJobManager.instance.jobs
          .map((j) => {
                'id': j.id,
                'type': j.type.name,
                'status': j.status.name,
                'prompt': j.prompt,
              })
          .toList();
      webSocket.sink.add(jsonEncode(jsonList));

      webSocket.stream.listen((message) {
        print('S? is $s');
      }, onDone: () => _clients.remove(webSocket));
    }));

    // Broadcast job updates
    AiCodeJobManager.instance.addListener(() {
      final jsonList = AiCodeJobManager.instance.jobs
          .map((j) => {
                'id': j.id,
                'type': j.type.name,
                'status': j.status.name,
                'prompt': j.prompt,
              })
          .toList();
      final payload = jsonEncode(jsonList);
      for (final client in _clients) {
        client.sink.add(payload);
      }
    });

    // Start Server
    final handler = const Pipeline().addMiddleware(logRequests()).addHandler(router.call);
    final server = await io.serve(handler, InternetAddress.anyIPv4, port);
    print('Local server listening on ${server.address.host}:${server.port}');
  }

  List<ContextImage> _parseImages(dynamic data) {
    if (data['contextImages'] == null) return [];
    return (data['contextImages'] as List)
        .map((img) => ContextImage(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              path: img['macFilePath'] ?? 'remote_image_${DateTime.now().microsecondsSinceEpoch}',
              base64: img['base64'],
              mimeType: img['mimeType'] ?? 'image/png',
              description: img['description'] ?? '',
            ))
        .toList();
  }
}
//TODO Update the local server API so remote/mobile requests cannot provide manual scope folders. Remove parsing/forwarding of `scopeFolderPaths` and `scopeFolderPath` from generic and plan workflow endpoints. Selecting a project should reset/initialize the active config for that root to default. Add optional config endpoints for the remote client if needed: list available configs for the current project, select active config, and create a named config from default. All server-triggered code-context workflows must use the active config on the Mac and return/record explicit errors when that config is invalid rather than falling back.
