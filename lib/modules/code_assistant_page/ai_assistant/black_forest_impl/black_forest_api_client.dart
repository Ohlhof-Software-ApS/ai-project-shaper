// lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_api_client.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;

//TODO rework this class, remove all unnecessary code. The flow works as follows: Submit the prompt to the API via post and retrieve pollen url, then poll until it says it's done and retrieve the image url from the json gotten from the last pollen call in the nested map from 'result' and then 'sample'. It's then download the jpg or png (or maybe other format, but should be in the url and potentially in a response header) and then convert it to base64 to fit the general interface of this class. Only use the http.Client client property for all http calls here.

/// Lightweight client for Black Forest Labs image generation (Flux) style APIs.
///
/// The API is expected to be an async job flow:
/// - POST a prompt -> returns an object that contains a polling URL (often called
///   "pollen_url"/"polling_url") or an id.
/// - Poll that URL until it returns a final result with image URLs or base64.
/// - Download all images and return as ImageResult.
class BlackForestApiClient {
  final String apiKey;
  final Uri baseUri;

  late final http.Client client;

  // Choose a resilient default; if a project-wide constant exists, wire it
  // via the constructor in the DS implementation.
  BlackForestApiClient({
    required this.apiKey,
    Uri? baseUri,
  }) : baseUri = baseUri ?? Uri.parse('https://api.bfl.ai') {
    client = http.Client();
  }

  // Starts an async image generation job and waits for completion.
  Future<ImageResult> generateFluxImage({
    required String prompt,
    int n = 1,
    String background = '',
    Duration requestTimeout = const Duration(seconds: 30),
    Duration pollInterval = const Duration(seconds: 1),
    Duration maxWait = const Duration(minutes: 60),
  }) async {
    final payload = <String, dynamic>{
      'prompt': prompt,
      // leniency for different field names used by providers
      'num_images': n,
      'n': n,
      if (background.trim().isNotEmpty) 'background': background.trim(),
    };

    Map<String, dynamic>? startResponse;
    Uri? pollingUrl;

    // Try candidate endpoints until one works.

    final uri = baseUri.replace(path: _joinPath(baseUri.path, 'v1/flux-pro-1.1'));

    try {
      startResponse = await _postJson(uri, payload, timeout: requestTimeout);

      pollingUrl = _extractPollingUrl(startResponse, baseUri);
    } on AiApiException catch (_) {
      // try next
      print('error: $_');
    }

    if (startResponse == null || pollingUrl == null) {
      throw UnexpectedResponseException(500, 'Could not start Black Forest image job or missing polling URL');
    }

    final jobDoneJson = await _pollForResult(pollingUrl, pollInterval: pollInterval, maxWait: maxWait);

    final images = await _extractImages(jobDoneJson);

    if (images.isEmpty) {
      throw UnexpectedResponseException(500, 'Black Forest job finished but no images returned');
    }

    return ImageResult(images);
  }

  Future<Map<String, dynamic>> _postJson(Uri uri, Map<String, dynamic> body, {Duration? timeout}) async {
    final res = await client.post(
      uri,
      headers: {'x-key': apiKey, 'Content-Type': 'application/json', 'accept': 'application/json'},
      body: jsonEncode(body),
    );

    if (res.statusCode == 401) {
      throw UnauthorizedException(_safeErrorMessage(res.body));
    }
    if (res.statusCode == 429) {
      throw RateLimitException(_safeErrorMessage(res.body));
    }
    if (res.statusCode == 400) {
      throw BadRequestException(_safeErrorMessage(res.body));
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeErrorMessage(res.body));
    }

    return jsonDecode(res.body) as Map<String, dynamic>;

    // try {
    //   final req = await client.postUrl(url).timeout(timeout ?? const Duration(seconds: 30));
    //   req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    //   req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');

    //   req.add(utf8.encode(jsonEncode(body)));
    //   final res = await req.close();
    //   final text = await res.transform(utf8.decoder).join();
    //   if (res.statusCode == 401) throw UnauthorizedException('Unauthorized');
    //   if (res.statusCode == 429) throw RateLimitException('Rate limited');
    //   if (res.statusCode >= 400) throw BadRequestException('HTTP ${res.statusCode}: $text');
    //   final jsonMap = jsonDecode(text) as Map<String, dynamic>;
    //   return jsonMap;
    // } on TimeoutException {
    //   throw AiApiException(408, 'Request timeout when calling ${url.toString()}');
    // } finally {
    //   client.close(force: true);
    // }
  }

  String _safeErrorMessage(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map && j['error']['message'] is String) {
        return j['error']['message'] as String;
      }
    } catch (_) {}
    return body;
  }

  Future<Map<String, dynamic>> _getJson(Uri uri, {Duration? timeout}) async {
    // final client = HttpClient();
    try {
      final res = await client.get(
        uri,
        headers: {'x-key': apiKey, 'Content-Type': 'application/json', 'accept': 'application/json'},
        // body: jsonEncode(body),
      );
      // final req = await client.getUrl(url).timeout(timeout ?? const Duration(seconds: 30));
      // req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      // final res = await req.close();
      // final text = await res.transform(utf8.decoder).join();
      // if (res.statusCode == 401) throw UnauthorizedException('Unauthorized');
      // if (res.statusCode == 429) throw RateLimitException('Rate limited');
      // if (res.statusCode >= 400) throw BadRequestException('HTTP ${res.statusCode}: $text');
      final jsonMap = jsonDecode(res.body) as Map<String, dynamic>;
      return jsonMap;
    } on TimeoutException {
      throw AiApiException(408, 'Request timeout when calling ${uri.toString()}');
    } finally {
      // client.close(force: true);
    }
  }

  Future<Uint8List> _downloadImage(Uri url, {Duration? timeout}) async {
    //TODO reimplement with using the existing client in the class and following the example of other post and ret
    // final client = HttpClient();
    // try {
  }

  Uri? _extractPollingUrl(Map<String, dynamic> json, Uri base) {
    // Common patterns observed across async image APIs
    final possibleKeys = ['pollen_url', 'polling_url', 'status_url', 'result_url'];
    for (final k in possibleKeys) {
      final v = json[k];
      if (v is String && v.trim().isNotEmpty) {
        return _toAbsoluteUri(base, v);
      }
    }

    // Many APIs return an id and expect polling at /.../generations/{id}
    final id = json['id']?.toString();
    if (id != null && id.isNotEmpty) {
      // Guess a few common poll paths
      final guesses = <Uri>[
        base.replace(path: _joinPath(base.path, 'v1/images/generations/$id')),
        base.replace(path: _joinPath(base.path, 'images/generations/$id')),
        base.replace(path: _joinPath(base.path, 'v1/flux/generations/$id')),
      ];
      return guesses.first;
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
      final now = DateTime.now();
      if (now.difference(start) > maxWait) {
        throw AiApiException(504, 'Polling timeout waiting for image generation');
      }

      final json = await _getJson(pollingUrl);
      // Check status-like fields
      final status = (json['status'] ?? json['state'] ?? json['phase'] ?? '').toString().toLowerCase();
      if (status.isEmpty) {
        // Some providers return images directly or a field like 'completed': true
        final completed = json['completed'] == true || json['success'] == true;
        if (completed) return json;
      }

      if (status == 'succeeded' || status == 'success' || status == 'completed' || status == 'done') {
        return json;
      }
      if (status == 'failed' || status == 'error' || status == 'canceled' || status == 'cancelled') {
        final msg = json['error']?.toString() ?? 'generation failed';
        throw AiApiException(500, 'Generation failed: $msg');
      }

      // Sometimes the presence of output is the signal
      final hasOutput = _hasOutputImages(json);
      if (hasOutput) return json;

      await Future.delayed(pollInterval);
    }
  }

  bool _hasOutputImages(Map<String, dynamic> json) {
    final keys = ['images', 'output', 'result', 'samples', 'image_urls'];
    for (final k in keys) {
      final v = json[k];
      if (v is List && v.isNotEmpty) return true;
      if (v is String && v.isNotEmpty) return true;
      if (v is Map && v.isNotEmpty) return true;
    }
    // single image direct key
    if (json['image'] is String && (json['image'] as String).isNotEmpty) return true;
    if (json['image_base64'] is String && (json['image_base64'] as String).isNotEmpty) return true;
    return false;
  }

  Future<List<Uint8List>> _extractImages(Map<String, dynamic> json) async {
    // Collect any strings that look like URLs or base64 data
    // final candidates = <String>[];

    // void addFrom(dynamic v) {
    //   if (v is String && v.trim().isNotEmpty) candidates.add(v.trim());
    //   if (v is List) {
    //     for (final e in v) {
    //       if (e is String && e.trim().isNotEmpty) candidates.add(e.trim());
    //       if (e is Map && e['url'] is String) candidates.add((e['url'] as String).trim());
    //     }
    //   }
    //   if (v is Map) {
    //     // common: { url: ..., b64_json: ... }
    //     if (v['sample'] is String) candidates.add((v['url'] as String).trim());
    //     if (v['b64_json'] is String) candidates.add((v['b64_json'] as String).trim());
    //     if (v['base64'] is String) candidates.add((v['base64'] as String).trim());
    //   }
    // }

    // addFrom(json['result']);

    final urlString = json['result']['sample'] as String;

    // if (json['image'] is String) candidates.add((json['image'] as String).trim());
    // if (json['image_base64'] is String) candidates.add((json['image_base64'] as String).trim());

    // // Deduplicate while preserving order
    // final seen = <String>{};
    // final unique = <String>[];
    // for (final c in candidates) {
    //   if (seen.add(c)) unique.add(c);
    // }

    // final images = <Uint8List>[];
    // for (final item in unique) {
    //   // data URI base64
    //   if (item.startsWith('data:image')) {
    //     final idx = item.indexOf('base64,');
    //     if (idx >= 0) {
    //       final b64 = item.substring(idx + 'base64,'.length);
    //       images.add(base64Decode(b64));
    //       continue;
    //     }
    //   }
    //   // raw base64 (heuristic)
    //   final isLikelyBase64 = RegExp(r'^[A-Za-z0-9+/=\n\r]+\s*"]').hasMatch(item) && !item.startsWith('http');
    //   if (isLikelyBase64) {
    //     try {
    //       images.add(base64Decode(item.replaceAll('\n', '').replaceAll('\r', '')));
    //       continue;
    //     } catch (_) {
    //       // fall through to attempt as URL
    //     }
    //   }

    // Otherwise treat as URL
    try {
      // final uri = _toAbsoluteUri(baseUri, item);
      List<Uint8List> images = List.empty(growable: true);
      final bytes = await _downloadImage(Uri.parse(urlString));
      images.add(bytes);
      return images;
    } catch (_) {
      // Skip broken entries silently to allow partial success
      throw Exception('downloading image did not work : $_');
    }
  }

  static Uri _toAbsoluteUri(Uri base, String maybeUrl) {
    final trimmed = maybeUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.parse(trimmed);
    }
    // Handle cases where API returns a path like "/v1/images/generations/123"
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
