import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:http/http.dart' as http;

/// Lightweight client for Black Forest Labs (Flux) style async image generation.
///
/// Flow:
/// - POST prompt to start a job -> response contains a polling URL (pollen_url/polling_url/etc.).
/// - Poll that URL until it completes and returns result.sample URL.
/// - Download the image and return it as bytes in ImageResult.
class BlackForestApiClient {
  final String apiKey;
  final Uri baseUri;

  // Only use this client for HTTP calls.
  late final http.Client client;

  BlackForestApiClient({
    required this.apiKey,
    Uri? baseUri,
  }) : baseUri = baseUri ?? Uri.parse('https://api.bfl.ai') {
    client = http.Client();
  }

  Future<ImageResult> generateFluxImage({
    required String prompt,
    String? imagePromptBase64,
    double imagePromptStrength = 0.1,
    Duration requestTimeout = const Duration(seconds: 30),
    Duration pollInterval = const Duration(seconds: 1),
    Duration maxWait = const Duration(minutes: 60),
    bool updateImage = false,
  }) async {
    // Build request payload.
    final payload = <String, dynamic>{
      'prompt': prompt,
      'output_format': 'png',
    };
    if (updateImage) {
      payload.addAll({'input_image': imagePromptBase64});
    } else if (imagePromptBase64 != null) {
      payload.addAll({'image_prompt': imagePromptBase64, 'image_prompt_strength': imagePromptStrength});
    }

    // Endpoint to start the job. Keep this resilient to backend changes.
    // var fluxproultra = 'v1/flux-pro-1.1-ultra';
    final fluxKontext = 'v1/flux-kontext-pro';
    final startUri = baseUri.replace(path: _joinPath(baseUri.path, fluxKontext));

    // 1) Start async job
    final startJson = await _postJson(startUri, payload, timeout: requestTimeout);
    final pollingUrl = _extractPollingUrl(startJson, baseUri);
    if (pollingUrl == null) {
      throw UnexpectedResponseException(500, 'Missing polling URL in start response');
    }

    // 2) Poll for completion
    final completedJson = await _pollForResult(
      pollingUrl,
      pollInterval: pollInterval,
      maxWait: maxWait,
    );

    // 3) Extract image URL from nested result.sample
    final images = await _extractImages(completedJson);
    if (images.isEmpty) {
      throw UnexpectedResponseException(500, 'Job finished but no images returned');
    }

    return ImageResult(images, commitMessage: 'image from ${prompt.substring(0, 20)}...');
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Duration? timeout,
  }) async {
    late http.Response res;
    try {
      res = await client
          .post(
            uri,
            headers: {
              'x-key': apiKey,
              'Content-Type': 'application/json',
              'accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout ?? const Duration(seconds: 30));
    } on TimeoutException {
      throw AiApiException(408, 'Request timeout when calling ${uri.toString()}');
    }

    _throwOnHttpError(res.statusCode, res.body);

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON in response');
    }
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    Duration? timeout,
  }) async {
    late http.Response res;
    try {
      res = await client.get(
        uri,
        headers: {
          'x-key': apiKey,
          'accept': 'application/json',
        },
      ).timeout(timeout ?? const Duration(seconds: 30));
    } on TimeoutException {
      throw AiApiException(408, 'Request timeout when calling ${uri.toString()}');
    }

    _throwOnHttpError(res.statusCode, res.body);

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON in response');
    }
  }

  Future<Uint8List> _downloadImage(
    Uri uri, {
    Duration? timeout,
  }) async {
    // Use only this.client for HTTP calls.
    late http.Response res;
    try {
      res = await client.get(
        uri,
        headers: {
          'accept': 'image/*,application/octet-stream',
        },
      ).timeout(timeout ?? const Duration(seconds: 60));
    } on TimeoutException {
      throw AiApiException(408, 'Image download timeout: ${uri.toString()}');
    }

    if (res.statusCode == 401) {
      throw UnauthorizedException(_safeErrorMessage(res.body));
    }
    if (res.statusCode == 429) {
      throw RateLimitException(_safeErrorMessage(res.body));
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, 'Failed to download image (${uri.toString()})');
    }

    return res.bodyBytes;
  }

  Uri? _extractPollingUrl(Map<String, dynamic> json, Uri base) {
    // Common field names for poll URL
    const possibleKeys = ['pollen_url', 'polling_url', 'status_url', 'result_url'];
    for (final k in possibleKeys) {
      final v = json[k];
      if (v is String && v.trim().isNotEmpty) {
        return _toAbsoluteUri(base, v);
      }
    }

    // Fallback: some APIs return an id and require a guessable path.
    final id = json['id']?.toString();
    if (id != null && id.isNotEmpty) {
      // default guess
      return base.replace(path: _joinPath(base.path, 'v1/images/generations/$id'));
    }
    return null;
  }

  Future<Map<String, dynamic>> _pollForResult(
    Uri pollingUrl, {
    required Duration pollInterval,
    required Duration maxWait,
  }) async {
    final start = DateTime.now();

    while (true) {
      if (DateTime.now().difference(start) > maxWait) {
        throw AiApiException(504, 'Polling timeout waiting for image generation');
      }

      final json = await _getJson(pollingUrl);

      // Prefer explicit status fields
      final status = (json['status'] ?? json['state'] ?? json['phase'] ?? '').toString().toLowerCase();
      if (status == 'succeeded' || status == 'success' || status == 'completed' || status == 'done') {
        return json;
      }
      if (status == 'failed' || status == 'error' || status == 'canceled' || status == 'cancelled') {
        final msg = json['error']?.toString() ?? 'generation failed';
        throw AiApiException(500, 'Generation failed: $msg');
      }

      // Some providers omit explicit status and provide result directly
      if (_hasOutputImages(json)) return json;

      await Future.delayed(pollInterval);
    }
  }

  bool _hasOutputImages(Map<String, dynamic> json) {
    // Heuristic presence checks
    final keys = ['images', 'output', 'result', 'samples', 'image_urls'];
    for (final k in keys) {
      final v = json[k];
      if (v is List && v.isNotEmpty) return true;
      if (v is String && v.isNotEmpty) return true;
      if (v is Map && v.isNotEmpty) return true;
    }
    if (json['image'] is String && (json['image'] as String).isNotEmpty) return true;
    if (json['image_base64'] is String && (json['image_base64'] as String).isNotEmpty) return true;
    return false;
  }

  Future<List<Uint8List>> _extractImages(Map<String, dynamic> json) async {
    // Expect nested result.sample according to Black Forest Labs responses.
    final result = json['result'];
    if (result is! Map<String, dynamic>) {
      throw UnexpectedResponseException(500, 'Missing result object in completed response');
    }

    final sampleUrl = result['sample'];
    if (sampleUrl is! String || sampleUrl.trim().isEmpty) {
      throw UnexpectedResponseException(500, 'Missing result.sample URL in completed response');
    }

    final bytes = await _downloadImage(Uri.parse(sampleUrl));
    return [bytes];
  }

  void _throwOnHttpError(int statusCode, String body) {
    if (statusCode == 401) {
      throw UnauthorizedException(_safeErrorMessage(body));
    }
    if (statusCode == 429) {
      throw RateLimitException(_safeErrorMessage(body));
    }
    if (statusCode == 400) {
      throw BadRequestException(_safeErrorMessage(body));
    }
    if (statusCode < 200 || statusCode >= 300) {
      throw UnexpectedResponseException(statusCode, _safeErrorMessage(body));
    }
  }

  String _safeErrorMessage(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map && j['error']['message'] is String) {
        return j['error']['message'] as String;
      }
      if (j is Map && j['message'] is String) {
        return j['message'] as String;
      }
    } catch (_) {}
    return body;
  }

  static Uri _toAbsoluteUri(Uri base, String maybeUrl) {
    final trimmed = maybeUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.parse(trimmed);
    }
    if (trimmed.startsWith('/')) {
      return base.replace(path: _joinPath(base.path, trimmed));
    }
    return base.replace(path: _joinPath(base.path, trimmed));
  }

  static String _joinPath(String a, String b) {
    final left = a.endsWith('/') ? a.substring(0, a.length - 1) : a;
    final right = b.startsWith('/') ? b.substring(1) : b;
    if (left.isEmpty) return '/$right';
    return '$left/$right';
  }
}
