import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/lyceum_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/lyceum_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/providers/openai_compatible_data_source.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:flutter/foundation.dart';

/// Micro Shaper v2: the providers a stage can be routed to. Never touches
/// `AiSourceFactory` — v2 builds its datasources itself.
///
/// `lyceum` is the EU open-weight slot with the v1 `LyceumDataSource`
/// (one shared endpoint, per-stage model id); `openaiCompatible` stays the
/// generic chat-completions slot for any other endpoint.
enum V2Provider { gemini, claude, lyceum, openaiCompatible }

extension V2ProviderX on V2Provider {
  /// Routing key as used in `v2_routing.json` and the stage log.
  String get key {
    switch (this) {
      case V2Provider.gemini:
        return 'gemini';
      case V2Provider.claude:
        return 'claude';
      case V2Provider.lyceum:
        return 'lyceum';
      case V2Provider.openaiCompatible:
        return 'openai_compatible';
    }
  }

  /// Human label for the UI.
  String get label {
    switch (this) {
      case V2Provider.gemini:
        return 'Gemini';
      case V2Provider.claude:
        return 'Claude';
      case V2Provider.lyceum:
        return 'Lyceum (EU open weights)';
      case V2Provider.openaiCompatible:
        return 'OpenAI-compatible';
    }
  }
}

/// Provider by routing key or enum name (case-insensitive, tolerant of
/// `openai`, `compat`, `openai-compatible`), null when unknown.
V2Provider? v2ProviderOf(dynamic raw) {
  final s = v2Str(raw).toLowerCase().replaceAll('-', '_');
  if (s.isEmpty) return null;
  for (final p in V2Provider.values) {
    if (p.key == s || p.name.toLowerCase() == s) return p;
  }
  if (s == 'openai' || s == 'compat' || s == 'openai_compat' || s.contains('compatible')) {
    return V2Provider.openaiCompatible;
  }
  return null;
}

/// The Gemini model every stage uses in the default `all-flash` table.
const String kV2FlashModel = 'gemini-3.8-flash';

/// The Claude model of the Claude presets.
// const String kV2ClaudeModel = 'claude-fable-5-1';
const String kV2ClaudeModel = 'claude-opus-5-5';

/// The Lyceum model of the `lyceum-executes` preset.
const String kV2LyceumModel = LyceumModels.defaultModel;

/// Output cap the Lyceum datasource is given when a route does not say otherwise.
const int kV2LyceumMaxOutputTokens = 65536;

const Map<V2Stage, ContextMode> _kDefaultContextModes = {
  V2Stage.specCraft: ContextMode.surface,
  V2Stage.planCraft: ContextMode.surface,
  V2Stage.wpExecute: ContextMode.selected,
  V2Stage.wpVerify: ContextMode.selected,
  V2Stage.reviewMap: ContextMode.full,
  V2Stage.reviewReduce: ContextMode.none,
};

/// Default model of a provider when a preset builds a table.
String v2DefaultModelFor(V2Provider provider) {
  switch (provider) {
    case V2Provider.gemini:
      return kV2FlashModel;
    case V2Provider.claude:
      return kV2ClaudeModel;
    case V2Provider.lyceum:
      return kV2LyceumModel;
    case V2Provider.openaiCompatible:
      return kV2FlashModel;
  }
}

/// Where one stage goes: provider, model, how much context it sees and an
/// optional output-token cap (used by the Lyceum and OpenAI-compatible
/// providers).
class RouteTarget {
  final V2Provider provider;
  final String model;
  final ContextMode contextMode;
  final int? maxOutputTokens;

  const RouteTarget({
    required this.provider,
    required this.model,
    required this.contextMode,
    this.maxOutputTokens,
  });

  /// Tolerant parse; every missing or unknown field falls back to [fallback].
  factory RouteTarget.fromJson(Map<String, dynamic> json, {required RouteTarget fallback}) {
    final model = v2Str(json['model']);
    final tokens = v2IntOf(json['maxOutputTokens'] ?? json['max_tokens'], 0);
    return RouteTarget(
      provider: v2ProviderOf(json['provider']) ?? fallback.provider,
      model: model.isEmpty ? fallback.model : model,
      contextMode: json.containsKey('contextMode')
          ? v2EnumByName(ContextMode.values, json['contextMode'], fallback.contextMode)
          : fallback.contextMode,
      maxOutputTokens: tokens > 0 ? tokens : fallback.maxOutputTokens,
    );
  }

  Map<String, dynamic> toJson() => {
        'provider': provider.key,
        'model': model,
        'contextMode': contextMode.name,
        if (maxOutputTokens != null) 'maxOutputTokens': maxOutputTokens,
      };

  RouteTarget copyWith(
      {V2Provider? provider, String? model, ContextMode? contextMode, int? maxOutputTokens}) {
    return RouteTarget(
      provider: provider ?? this.provider,
      model: model ?? this.model,
      contextMode: contextMode ?? this.contextMode,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
    );
  }

  /// `gemini/gemini-3.8-flash · surface`
  String get label => '${provider.key}/$model · ${contextMode.name}';
}

/// Stage → target, plus the OpenAI-compatible endpoint and the preset name
/// the table was derived from (`custom` once edited).
class RoutingTable {
  static const String presetAllFlash = 'all-flash';
  static const String presetAllClaude = 'all-claude';
  static const String presetClaudePlansFlashExecutes = 'claude-plans-flash-executes';
  static const String presetClaudeFullContext = 'claude-full-context';
  static const String presetLyceumExecutes = 'lyceum-executes';
  static const String presetCustom = 'custom';

  /// The presets the UI offers, in display order.
  static const List<String> presetNames = [
    presetAllFlash,
    presetAllClaude,
    presetClaudePlansFlashExecutes,
    presetClaudeFullContext,
    presetLyceumExecutes,
  ];

  final Map<V2Stage, RouteTarget> routes;
  final String? openaiCompatBaseUrl;
  final String? openaiCompatApiKey;
  final String presetName;

  RoutingTable({
    required Map<V2Stage, RouteTarget> routes,
    this.openaiCompatBaseUrl,
    this.openaiCompatApiKey,
    this.presetName = presetCustom,
  }) : routes = Map.unmodifiable(routes);

  static Map<V2Stage, RouteTarget> _build(
    V2Provider Function(V2Stage) providerOf, {
    ContextMode Function(V2Stage)? modeOf,
  }) {
    return {
      for (final s in V2Stage.values)
        s: RouteTarget(
          provider: providerOf(s),
          model: v2DefaultModelFor(providerOf(s)),
          contextMode: modeOf?.call(s) ?? _kDefaultContextModes[s]!,
          maxOutputTokens: providerOf(s) == V2Provider.lyceum ? kV2LyceumMaxOutputTokens : null,
        ),
    };
  }

  /// The hardcoded default: every stage Gemini Flash, default context modes.
  factory RoutingTable.allFlash() =>
      RoutingTable(routes: _build((_) => V2Provider.gemini), presetName: presetAllFlash);

  /// Every stage Claude, same context modes as the Flash default.
  factory RoutingTable.allClaude() =>
      RoutingTable(routes: _build((_) => V2Provider.claude), presetName: presetAllClaude);

  /// Claude thinks (spec, plan, review reducer), Flash executes and verifies.
  factory RoutingTable.claudePlansFlashExecutes() => RoutingTable(
        routes: _build((s) => s == V2Stage.specCraft || s == V2Stage.planCraft || s == V2Stage.reviewReduce
            ? V2Provider.claude
            : V2Provider.gemini),
        presetName: presetClaudePlansFlashExecutes,
      );

  /// All Claude, execute and verify see the FULL snapshot — the "Fable with
  /// less noise" A/B lever against the v1 mega call.
  factory RoutingTable.claudeFullContext() => RoutingTable(
        routes: _build(
          (_) => V2Provider.claude,
          modeOf: (s) =>
              s == V2Stage.wpExecute || s == V2Stage.wpVerify ? ContextMode.full : _kDefaultContextModes[s]!,
        ),
        presetName: presetClaudeFullContext,
      );

  /// Flash thinks (spec, plan, review reducer), the Lyceum open-weight model
  /// executes, verifies and maps — the EU sovereignty experiment.
  factory RoutingTable.lyceumExecutes() => RoutingTable(
        routes: _build((s) => s == V2Stage.wpExecute || s == V2Stage.wpVerify || s == V2Stage.reviewMap
            ? V2Provider.lyceum
            : V2Provider.gemini),
        presetName: presetLyceumExecutes,
      );

  /// Preset by name; unknown names yield the Flash default.
  static RoutingTable preset(String name) {
    switch (name.trim().toLowerCase()) {
      case presetAllClaude:
        return RoutingTable.allClaude();
      case presetClaudePlansFlashExecutes:
        return RoutingTable.claudePlansFlashExecutes();
      case presetClaudeFullContext:
        return RoutingTable.claudeFullContext();
      case presetLyceumExecutes:
        return RoutingTable.lyceumExecutes();
      default:
        return RoutingTable.allFlash();
    }
  }

  /// The default context mode of a stage (independent of any table).
  static ContextMode defaultContextMode(V2Stage stage) => _kDefaultContextModes[stage]!;

  factory RoutingTable.fromJson(Map<String, dynamic> json) {
    final defaults = RoutingTable.allFlash();
    final routes = <V2Stage, RouteTarget>{};

    final rawStages = json['stages'] ?? json['routes'];
    final byStage = <V2Stage, Map<String, dynamic>>{};
    if (rawStages is Map) {
      rawStages.forEach((k, v) {
        final stage = v2StageOf(k.toString());
        if (stage == null || v is! Map) return;
        byStage[stage] = Map<String, dynamic>.from(v);
      });
    }

    for (final s in V2Stage.values) {
      final fallback = defaults.routes[s]!;
      final raw = byStage[s];
      routes[s] = raw == null ? fallback : RouteTarget.fromJson(raw, fallback: fallback);
    }

    String? baseUrl;
    String? apiKey;
    final compat = json['openaiCompatible'] ?? json['openai_compatible'];
    if (compat is Map) {
      baseUrl = v2Str(compat['baseUrl'] ?? compat['base_url']);
      apiKey = v2Str(compat['apiKey'] ?? compat['api_key']);
    }
    baseUrl = v2Str(baseUrl ?? json['openaiCompatBaseUrl']);
    apiKey = v2Str(apiKey ?? json['openaiCompatApiKey']);

    final preset = v2Str(json['preset'] ?? json['presetName']);

    return RoutingTable(
      routes: routes,
      openaiCompatBaseUrl: baseUrl.isEmpty ? null : baseUrl,
      openaiCompatApiKey: apiKey.isEmpty ? null : apiKey,
      presetName: preset.isEmpty ? presetCustom : preset,
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': presetName,
        'stages': {for (final s in V2Stage.values) s.key: targetFor(s).toJson()},
        'openaiCompatible': {
          'baseUrl': openaiCompatBaseUrl ?? '',
          'apiKey': openaiCompatApiKey ?? '',
        },
      };

  String toPrettyJson() => v2Pretty.convert(toJson());

  /// Stage key → `provider/model · contextMode` (+ `preset`) — what the
  /// MicroPlan stores as its routing snapshot.
  Map<String, dynamic> toSnapshot() => {
        'preset': presetName,
        for (final s in V2Stage.values) s.key: targetFor(s).label,
      };

  RouteTarget targetFor(V2Stage stage) => routes[stage] ?? RoutingTable.allFlash().routes[stage]!;

  /// A copy with one stage rerouted; the preset name becomes `custom`.
  RoutingTable withTarget(V2Stage stage, RouteTarget target) {
    final next = Map<V2Stage, RouteTarget>.from(routes)..[stage] = target;
    return RoutingTable(
      routes: next,
      openaiCompatBaseUrl: openaiCompatBaseUrl,
      openaiCompatApiKey: openaiCompatApiKey,
      presetName: presetCustom,
    );
  }

  RoutingTable copyWith({
    Map<V2Stage, RouteTarget>? routes,
    String? openaiCompatBaseUrl,
    String? openaiCompatApiKey,
    String? presetName,
  }) {
    return RoutingTable(
      routes: routes ?? this.routes,
      openaiCompatBaseUrl: openaiCompatBaseUrl ?? this.openaiCompatBaseUrl,
      openaiCompatApiKey: openaiCompatApiKey ?? this.openaiCompatApiKey,
      presetName: presetName ?? this.presetName,
    );
  }

  /// Key from the file, else env `OPENAI_COMPAT_API_KEY`, else ''.
  String get effectiveCompatApiKey {
    final fromFile = (openaiCompatApiKey ?? '').trim();
    if (fromFile.isNotEmpty) return fromFile;
    return (Platform.environment['OPENAI_COMPAT_API_KEY'] ?? '').trim();
  }

  bool get hasCompatEndpoint => (openaiCompatBaseUrl ?? '').trim().isNotEmpty;

  /// Providers any stage of this table routes to.
  Set<V2Provider> get usedProviders => routes.values.map((t) => t.provider).toSet();
}

/// Micro Shaper v2: stage → provider/model/context mode, persisted in
/// `<workspace meta>/v2_routing.json` (defaults written when absent).
/// Builds the datasources for a stage without touching `AiSourceFactory`.
class StageRouter {
  StageRouter._();

  static final StageRouter instance = StageRouter._();

  static const String fileName = 'v2_routing.json';

  /// The current table; starts with the Flash default until [load] ran.
  final ValueNotifier<RoutingTable> tableNotifier = ValueNotifier<RoutingTable>(RoutingTable.allFlash());

  bool _loaded = false;

  RoutingTable get table => tableNotifier.value;

  bool get isLoaded => _loaded;

  static String filePath() => '${MetaStore.workspaceMetaRoot()}/$fileName';

  /// Reads the routing file; writes the defaults when it does not exist. A
  /// broken file is left untouched and the defaults are used.
  Future<RoutingTable> load({bool force = false}) async {
    if (_loaded && !force) return table;

    final file = File(filePath());
    try {
      if (!await file.exists()) {
        final defaults = RoutingTable.allFlash();
        await _write(defaults);
        tableNotifier.value = defaults;
      } else {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          tableNotifier.value = RoutingTable.fromJson(Map<String, dynamic>.from(decoded));
        } else {
          print('StageRouter: ${file.path} is not a JSON object — using defaults.');
        }
      }
    } catch (e) {
      print('StageRouter: failed to read ${file.path} ($e) — using defaults.');
    }

    _loaded = true;
    return table;
  }

  /// Persists [table] and makes it current.
  Future<RoutingTable> save(RoutingTable table) async {
    await _write(table);
    tableNotifier.value = table;
    _loaded = true;
    return table;
  }

  /// Saves the named preset (keeps the compat endpoint of the current table).
  Future<RoutingTable> applyPreset(String name) {
    final p = RoutingTable.preset(name);
    return save(p.copyWith(
      openaiCompatBaseUrl: table.openaiCompatBaseUrl,
      openaiCompatApiKey: table.openaiCompatApiKey,
    ));
  }

  Future<void> _write(RoutingTable table) async {
    final file = File(filePath());
    await file.parent.create(recursive: true);
    await file.writeAsString('${table.toPrettyJson()}\n');
  }

  RouteTarget targetFor(V2Stage stage) => table.targetFor(stage);

  /// The datasource for [stage] as routed. Throws [StateError] when the
  /// OpenAI-compatible endpoint is routed but has no base URL.
  AiDataSource dataSourceFor(
    V2Stage stage, {
    required String projectRoot,
    required String additionalInstructions,
  }) {
    final t = targetFor(stage);
    switch (t.provider) {
      case V2Provider.gemini:
        return GeminiDataSource(
          apiKey: kGeminiApiKey,
          projectRoot: projectRoot,
          additionalInstructions: additionalInstructions,
          model: t.model,
        );
      case V2Provider.claude:
        return ClaudeDataSource(
          apiKey: kClaudeApiKey,
          projectRoot: projectRoot,
          additionalInstructions: additionalInstructions,
          model: t.model,
        );
      case V2Provider.lyceum:
        return LyceumDataSource(
          apiKey: kLyceumApiKey,
          projectRoot: projectRoot,
          additionalInstructions: additionalInstructions,
          model: t.model,
          maxOutputTokens: t.maxOutputTokens ?? kV2LyceumMaxOutputTokens,
        );
      case V2Provider.openaiCompatible:
        final baseUrl = (table.openaiCompatBaseUrl ?? '').trim();
        if (baseUrl.isEmpty) {
          throw StateError(
            'Stage ${stage.key} is routed to the OpenAI-compatible provider, but no baseUrl is set in ${filePath()}.',
          );
        }
        return OpenAiCompatibleDataSource(
          projectRoot: projectRoot,
          additionalInstructions: additionalInstructions,
          baseUrl: baseUrl,
          apiKey: table.effectiveCompatApiKey,
          model: t.model,
          maxOutputTokens: t.maxOutputTokens,
        );
    }
  }

  /// Key present (compat: base URL + key present). [table] defaults to the
  /// current one.
  bool isAvailable(V2Provider provider, {RoutingTable? table}) {
    final tbl = table ?? this.table;
    switch (provider) {
      case V2Provider.gemini:
        return kGeminiApiKey.trim() != kUnknown && kGeminiApiKey.trim().isNotEmpty;
      case V2Provider.claude:
        return kClaudeApiKey.trim() != kUnknown && kClaudeApiKey.trim().isNotEmpty;
      case V2Provider.lyceum:
        return kLyceumApiKey.trim() != kUnknown && kLyceumApiKey.trim().isNotEmpty;
      case V2Provider.openaiCompatible:
        return tbl.hasCompatEndpoint && tbl.effectiveCompatApiKey.isNotEmpty;
    }
  }

  /// Providers the table routes to that are not usable right now — the UI
  /// warns before a run instead of failing on the first call.
  List<V2Provider> unavailableProviders({RoutingTable? table}) {
    final tbl = table ?? this.table;
    return tbl.usedProviders.where((p) => !isAvailable(p, table: tbl)).toList(growable: false);
  }
}
