import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
    final fluxKontext = 'v1/flux-kontext-pro';
    final startUri = baseUri.replace(path: _joinPath(baseUri.path, fluxKontext));

    // 1) Start async job
    final startJson = await _postJson(
      startUri,
      payload,
      timeout: requestTimeout,
      phase: 'start_request',
    );

    final pollingUrl = _extractPollingUrl(startJson, baseUri);
    if (pollingUrl == null) {
      throw ResponseParseException(
        'Missing polling URL in start response',
        statusCode: 200,
        rawResponse: jsonEncode(startJson),
        retryable: true,
        phase: 'start_response_parse',
        detailsCode: 'BF_MISSING_POLLING_URL',
      );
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
      throw ResponseParseException(
        'Job finished but no images returned',
        statusCode: 200,
        rawResponse: jsonEncode(completedJson),
        retryable: true,
        phase: 'poll_response_parse',
        detailsCode: 'BF_NO_IMAGES_RETURNED',
      );
    }

    return ImageResult(images, commitMessage: 'image from ${prompt.substring(0, 20)}...');
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Duration? timeout,
    required String phase,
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
      throw NetworkException(
        'Request timeout when calling ${uri.toString()}',
        statusCode: 408,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_START_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error when calling ${uri.toString()}: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_START_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error when calling ${uri.toString()}: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_START_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: phase);

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ResponseParseException(
        'Invalid JSON in response',
        statusCode: res.statusCode,
        rawResponse: res.body,
        retryable: true,
        phase: 'start_response_parse',
        detailsCode: 'BF_START_INVALID_JSON',
      );
    }
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    Duration? timeout,
    required String phase,
  }) async {
    late http.Response res;
    try {
      res = await client
          .get(
            uri,
            headers: {
              'x-key': apiKey,
              'accept': 'application/json',
            },
          )
          .timeout(timeout ?? const Duration(seconds: 30));
    } on TimeoutException {
      throw NetworkException(
        'Request timeout when calling ${uri.toString()}',
        statusCode: 408,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_POLL_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error when calling ${uri.toString()}: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_POLL_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error when calling ${uri.toString()}: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_POLL_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: phase);

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ResponseParseException(
        'Invalid JSON in response',
        statusCode: res.statusCode,
        rawResponse: res.body,
        retryable: true,
        phase: 'poll_response_parse',
        detailsCode: 'BF_POLL_INVALID_JSON',
      );
    }
  }

  Future<Uint8List> _downloadImage(
    Uri uri, {
    Duration? timeout,
  }) async {
    // Use only this.client for HTTP calls.
    late http.Response res;
    try {
      res = await client
          .get(
            uri,
            headers: {
              'accept': 'image/*,application/octet-stream',
            },
          )
          .timeout(timeout ?? const Duration(seconds: 60));
    } on TimeoutException {
      throw NetworkException(
        'Image download timeout: ${uri.toString()}',
        statusCode: 408,
        retryable: true,
        phase: 'download',
        detailsCode: 'BF_DOWNLOAD_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Image download network error: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'download',
        detailsCode: 'BF_DOWNLOAD_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'Image download client error: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'download',
        detailsCode: 'BF_DOWNLOAD_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'download');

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
        throw NetworkException(
          'Polling timeout waiting for image generation',
          statusCode: 504,
          retryable: true,
          phase: 'poll',
          detailsCode: 'BF_POLL_MAX_WAIT_TIMEOUT',
        );
      }

      final json = await _getJson(pollingUrl, phase: 'poll_request');

      // Prefer explicit status fields
      final status = (json['status'] ?? json['state'] ?? json['phase'] ?? '').toString().toLowerCase();
      if (status == 'succeeded' || status == 'success' || status == 'completed' || status == 'done') {
        return json;
      }
      if (status == 'failed' || status == 'error' || status == 'canceled' || status == 'cancelled') {
        final msg = json['error']?.toString() ?? 'generation failed';
        throw UnexpectedResponseException(
          500,
          'Generation failed: $msg',
          rawResponse: jsonEncode(json),
          failureCategory: AiFailureCategory.httpFailure,
          retryable: false,
          phase: 'poll',
          detailsCode: 'BF_JOB_FAILED',
        );
      }

      // Some providers omit explicit status and provide result directly
      if (_hasOutputImages(json)) return json;

      await Future.delayed(pollInterval);
    }
  }

  bool _hasOutputImages(Map<String, dynamic> json) {
    // Heuristic presence checks
    const keys = ['images', 'output', 'result', 'samples', 'image_urls'];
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
      throw ResponseParseException(
        'Missing result object in completed response',
        statusCode: 200,
        rawResponse: jsonEncode(json),
        retryable: true,
        phase: 'poll_response_parse',
        detailsCode: 'BF_MISSING_RESULT_OBJECT',
      );
    }

    final sampleUrl = result['sample'];
    if (sampleUrl is! String || sampleUrl.trim().isEmpty) {
      throw ResponseParseException(
        'Missing result.sample URL in completed response',
        statusCode: 200,
        rawResponse: jsonEncode(json),
        retryable: true,
        phase: 'poll_response_parse',
        detailsCode: 'BF_MISSING_RESULT_SAMPLE_URL',
      );
    }

    final bytes = await _downloadImage(Uri.parse(sampleUrl));
    return [bytes];
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    if (statusCode == 401) {
      throw UnauthorizedException(
        _safeErrorMessage(body),
        rawResponse: body,
        phase: phase,
        detailsCode: 'BF_HTTP_401_UNAUTHORIZED',
      );
    }
    if (statusCode == 429) {
      throw RateLimitException(
        _safeErrorMessage(body),
        rawResponse: body,
        phase: phase,
        detailsCode: 'BF_HTTP_429_RATE_LIMIT',
      );
    }
    if (statusCode == 400) {
      throw BadRequestException(
        _safeErrorMessage(body),
        rawResponse: body,
        phase: phase,
        detailsCode: 'BF_HTTP_400_BAD_REQUEST',
      );
    }

    if (statusCode >= 500) {
      throw UnexpectedResponseException(
        statusCode,
        _safeErrorMessage(body),
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_HTTP_${statusCode}_SERVER',
      );
    }

    if (statusCode == 408) {
      throw UnexpectedResponseException(
        statusCode,
        _safeErrorMessage(body),
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'BF_HTTP_408_TIMEOUT',
      );
    }

    if (statusCode < 200 || statusCode >= 300) {
      throw UnexpectedResponseException(
        statusCode,
        _safeErrorMessage(body),
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: false,
        phase: phase,
        detailsCode: 'BF_HTTP_${statusCode}_UNEXPECTED',
      );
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
