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
import 'package:ai_project_shaper/constants.dart';

class LocalServer {
  LocalServer._internal();
  static final LocalServer instance = LocalServer._internal();

  final List<WebSocketChannel> _clients = [];

  Future<void> start({int port = 8090}) async {
    if (!Platform.isMacOS) return;
    final router = Router();
    const fs = FileSystemDataSourceIo();

    router.get('/api/projects', (Request request) async {
      final projects = await ProjectService.getProjectsWithSummaries(kAiProjectsFolderPath);
      final jsonList =
          projects.map((p) => {'name': p.name, 'path': p.path, 'summary': p.summaryMarkdown}).toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    router.get('/api/fs/list', (Request request) async {
      final dir = request.url.queryParameters['dir'] ?? currentGlobalEditorRootPath;
      final nodes = await fs.listDirectory(dir);
      final jsonList = nodes
          .map((n) => {
                'name': n.name,
                'path': n.path,
                'isDirectory': n.isDirectory,
              })
          .toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    router.get('/api/fs/file', (Request request) async {
      final path = request.url.queryParameters['path'];
      if (path == null) return Response.badRequest(body: 'Missing path parameter');

      final node = await fs.getNode(path);
      if (node == null || node.isDirectory) return Response.notFound('File not found');

      // Read the actual file content
      final file = File(node.path);
      final content = await file.readAsString();

      return Response.ok(
          jsonEncode({
            'name': node.name,
            'path': node.path,
            'content': content, // Added content
          }),
          headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/generic', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);
      final prompt = data['prompt'] ?? '';
      await AssistantWorkflowService.instance.askGenericAssistantWithParams(
        prompt: prompt,
        attachCode: data['attachCode'] ?? false,
        scopeFolderPath: data['scopeFolderPath'],
        useGoogleSearch: data['useGoogleSearch'] ?? false,
        contextImages: _parseImages(data), // <-- CHANGE THIS from []
        overrideConversationId: data['conversationId'],
        rootPath: currentGlobalEditorRootPath,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    // Fix the Plan endpoint
    router.post('/api/workflows/plan', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);

      await AssistantWorkflowService.instance.startPlanWorkflow(
        flowName: data['flowName'] ?? 'remote_plan',
        jobPrompt: data['prompt'] ?? '',
        planDataSourceInput: data['prompt'] ?? '',
        rootPath: currentGlobalEditorRootPath,
        scopeFolderPath: data['scopeFolderPath'], // Don't hardcode to null
        applyOverrideSelection: true,
        contextImages: _parseImages(data), // Parse actual images
        alwaysAutoRun: data['alwaysAutoRun'] ?? true,
        visualReviewEnabled: data['visualReviewEnabled'] ?? false,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    // Fix the Resolve endpoint to accept images from mobile human review
    router.post('/api/jobs/<id>/resolve', (Request request, String id) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);

      // If the user sends images back from the phone during human review
      final resolvedImages = _parseImages(data);

      GlobalJobStarter.instance.resolvePendingAction(id, resolvedImages.isNotEmpty ? resolvedImages : null);

      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/artwork', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);
      await AssistantWorkflowService.instance.runArtworkPipeline(
        promptInput: data['prompt'] ?? '',
        contextImages: _parseImages(data), // <-- CHANGE THIS from []
        imageAspectRatio: data['aspectRatio'] ?? '1:1',
        imageResolution: data['resolution'] ?? '1K',
        imagesPerScene: data['imagesPerScene'] ?? 1,
        numberOfScenes: data['numberOfScenes'] ?? 1,
        rootPath: currentGlobalEditorRootPath,
      );
      return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
    });

    router.post('/api/workflows/save_plan', (Request request) async {
      final body = await request.readAsString();
      final data = jsonDecode(body);
      final path = data['targetPath'];
      final prompt = data['prompt'];
      if (path != null && prompt != null) {
        await AssistantWorkflowService.instance.savePlan(targetPath: path, prompt: prompt);
        return Response.ok(jsonEncode({'status': 'ok'}), headers: {'Content-Type': 'application/json'});
      }
      return Response.badRequest();
    });

    router.get('/api/jobs', (Request request) {
      final jobs = AiCodeJobManager.instance.jobs;
      final jsonList = jobs
          .map((j) => {
                'id': j.id,
                'type': j.type.name,
                'status': j.status.name,
                'prompt': j.prompt,
              })
          .toList();
      return Response.ok(jsonEncode(jsonList), headers: {'Content-Type': 'application/json'});
    });

    router.get('/api/jobs/stream', webSocketHandler((WebSocketChannel webSocket, String? s) {
      _clients.add(webSocket);
      print('webSocket onConnection s is $s');
      webSocket.stream.listen((message) {
        print('webSocket.stream.listen s is $s');
      }, onDone: () {
        print('webSocket.stream.listen onDone s is $s');
        _clients.remove(webSocket);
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
            jsonEncode({
              'name': node.name,
              'path': node.path,
              'content': content,
              'isImage': isImage, // Let the mobile app know how to render it
            }),
            headers: {'Content-Type': 'application/json'});
      });

      // 2. SET ACTIVE PROJECT ENDPOINT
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

      // 3. FETCH CONVERSATIONS ENDPOINT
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

      // 4. FETCH JOB RESULTS ENDPOINT (To view images/code diffs on mobile)
      router.get('/api/jobs/<id>/result', (Request request, String id) {
        try {
          final job = AiCodeJobManager.instance.jobs.firstWhere((j) => j.id == id);
          final res = job.result;
          if (res == null) return Response.notFound('No result yet');

          // Extract basic data to show on mobile
          Map<String, dynamic> out = {'type': res.runtimeType.toString()};

          if (res is SimpleTextResult) {
            out['content'] = res.content;
          } else if (res is ImageResult) {
            out['imagesBase64'] = res.images.map((bytes) => base64Encode(bytes)).toList();
          } else if (res is CodePlanResult) {
            out['result'] = res.result;
            out['tasks'] = res.tasks;
          } else if (res is CodeUpdateResult) {
            out['files'] = res.files.map((f) => {'fileName': f.fileName, 'code': f.code}).toList();
          } else {
            out['rawJson'] = res.rawJson; // Fallback
          }

          return Response.ok(jsonEncode(out), headers: {'Content-Type': 'application/json'});
        } catch (_) {
          return Response.notFound('Job not found');
        }
      });
    }));

    AiCodeJobManager.instance.addListener(() {
      final jobs = AiCodeJobManager.instance.jobs;
      final jsonList = jobs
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

    final handler = const Pipeline().addMiddleware(logRequests()).addHandler(router.call);
    final server = await io.serve(handler, InternetAddress.anyIPv4, port);
    print('Local server listening on ${server.address.host}:${server.port}');
  }

  List<ContextImage> _parseImages(dynamic data) {
    if (data['contextImages'] == null) return [];
    return (data['contextImages'] as List)
        .map((img) => ContextImage(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              // Use macFilePath if provided, otherwise dummy name for base64 remote images
              path: img['macFilePath'] ?? 'remote_image_${DateTime.now().microsecondsSinceEpoch}',
              base64: img['base64'], // Will be null if we passed macFilePath, letting Mac read SSD
              mimeType: img['mimeType'] ?? 'image/png',
              description: img['description'] ?? '',
            ))
        .toList();
  }
}
