import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/model_pricing.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';

/// Micro Shaper v2: the append-only per-call log of a plan
/// (`workplan_<id>/micro/v2_calls.jsonl`, one [StageLogEntry] per line — the
/// path WP 1 fixed in `MicroPlanStore.callLogFileRel`). Writes never throw.
class MicroCallLog {
  MicroCallLog._();

  static String filePath(String projectRoot, String planId) =>
      WorkPlanStore.instance.absPathFor(projectRoot, MicroPlanStore.callLogFileRel(planId));

  /// Appends one line; failures are printed, never thrown.
  static Future<void> append(String projectRoot, String planId, StageLogEntry entry) async {
    try {
      final file = File(filePath(projectRoot, planId));
      await file.parent.create(recursive: true);
      await file.writeAsString('${jsonEncode(entry.toJson())}\n', mode: FileMode.append);
    } catch (e) {
      print('MicroCallLog: append failed: $e');
    }
  }

  /// All entries, oldest first; malformed lines are skipped.
  static Future<List<StageLogEntry>> read(String projectRoot, String planId) async {
    final out = <StageLogEntry>[];
    try {
      final file = File(filePath(projectRoot, planId));
      if (!await file.exists()) return out;
      for (final line in await file.readAsLines()) {
        final t = line.trim();
        if (t.isEmpty) continue;
        try {
          final decoded = jsonDecode(t);
          if (decoded is Map) out.add(StageLogEntry.fromJson(Map<String, dynamic>.from(decoded)));
        } catch (_) {}
      }
    } catch (_) {}
    return out;
  }

  /// A log entry for one routed call. The model is the one the provider
  /// reported when known, else the routed one.
  static StageLogEntry entry({
    required V2Stage stage,
    required RouteTarget target,
    int? wpIndex,
    StructuredCallUsage usage = StructuredCallUsage.zero,
    int fullFiles = 0,
    int surfaceFiles = 0,
    Duration duration = Duration.zero,
    int retries = 0,
  }) {
    return StageLogEntry(
      at: DateTime.now(),
      stage: stage.key,
      wpIndex: wpIndex,
      provider: target.provider.key,
      model: usage.model.trim().isNotEmpty ? usage.model.trim() : target.model,
      contextMode: target.contextMode.name,
      fullFiles: fullFiles,
      surfaceFiles: surfaceFiles,
      inputTokens: usage.inputTokens,
      outputTokens: usage.outputTokens,
      durationMs: duration.inMilliseconds,
      retries: retries,
    );
  }
}

/// Totals over a set of log entries (one bucket = whole run, one stage or one
/// provider). Cost comes from the hardcoded [ModelPricing] map; calls whose
/// MODEL has no price are counted separately instead of priced at zero — a
/// priced model with no reported usage simply costs 0.
class MicroCallBucket {
  final int calls;
  final int inputTokens;
  final int outputTokens;
  final int durationMs;
  final int retries;
  final double knownCostUsd;
  final int callsWithUnknownCost;

  const MicroCallBucket({
    this.calls = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.durationMs = 0,
    this.retries = 0,
    this.knownCostUsd = 0,
    this.callsWithUnknownCost = 0,
  });

  factory MicroCallBucket.from(Iterable<StageLogEntry> entries) {
    var calls = 0, inTok = 0, outTok = 0, ms = 0, retries = 0, unknown = 0;
    var cost = 0.0;
    for (final e in entries) {
      calls++;
      inTok += e.inputTokens;
      outTok += e.outputTokens;
      ms += e.durationMs;
      retries += e.retries;
      final price = ModelPricing.textPriceFor(e.model);
      if (price == null) {
        unknown++;
      } else {
        cost += e.inputTokens / 1e6 * price.inPerMTok + e.outputTokens / 1e6 * price.outPerMTok;
      }
    }
    return MicroCallBucket(
      calls: calls,
      inputTokens: inTok,
      outputTokens: outTok,
      durationMs: ms,
      retries: retries,
      knownCostUsd: cost,
      callsWithUnknownCost: unknown,
    );
  }

  Duration get duration => Duration(milliseconds: durationMs);

  /// `~$0.42` or `~$0.42 (+2 call(s) with unknown price)`; `no calls yet`.
  String get costLabel {
    if (calls == 0) return 'no calls yet';
    final base = '~${ModelPricing.formatUsd(knownCostUsd)}';
    return callsWithUnknownCost == 0 ? base : '$base (+$callsWithUnknownCost call(s) with unknown price)';
  }

  /// `84.2k in / 12.1k out tokens`
  String get tokensLabel => '${_k(inputTokens)} in / ${_k(outputTokens)} out tokens';

  /// `7 call(s) · 3m 12s · 84.2k in / 12.1k out tokens · ~$0.42`
  String get label =>
      '$calls call(s) · ${ModelPricing.formatDuration(duration)} · $tokensLabel · $costLabel';

  static String _k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
}

/// Run totals plus per-stage and per-provider breakdown (keys sorted).
class MicroCallStats {
  final MicroCallBucket total;
  final Map<String, MicroCallBucket> byStage;
  final Map<String, MicroCallBucket> byProvider;

  const MicroCallStats({required this.total, required this.byStage, required this.byProvider});

  factory MicroCallStats.from(List<StageLogEntry> entries) {
    final stages = <String, List<StageLogEntry>>{};
    final providers = <String, List<StageLogEntry>>{};
    for (final e in entries) {
      final stage = e.stage.trim().isEmpty ? 'unknown' : e.stage.trim();
      final provider = e.provider.trim().isEmpty ? 'unknown' : e.provider.trim();
      stages.putIfAbsent(stage, () => <StageLogEntry>[]).add(e);
      providers.putIfAbsent(provider, () => <StageLogEntry>[]).add(e);
    }

    Map<String, MicroCallBucket> buckets(Map<String, List<StageLogEntry>> src) {
      final keys = src.keys.toList()..sort();
      return Map.unmodifiable({for (final k in keys) k: MicroCallBucket.from(src[k]!)});
    }

    return MicroCallStats(
      total: MicroCallBucket.from(entries),
      byStage: buckets(stages),
      byProvider: buckets(providers),
    );
  }

  static const MicroCallStats empty = MicroCallStats(
    total: MicroCallBucket(),
    byStage: <String, MicroCallBucket>{},
    byProvider: <String, MicroCallBucket>{},
  );

  int get calls => total.calls;
  int get inputTokens => total.inputTokens;
  int get outputTokens => total.outputTokens;
  Duration get totalDuration => total.duration;
  double get knownCostUsd => total.knownCostUsd;
  int get callsWithUnknownCost => total.callsWithUnknownCost;
  String get costLabel => total.costLabel;

  /// Markdown table of the breakdown (for run summaries).
  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('| Stage | Calls | Tokens in/out | Time | Cost |')
      ..writeln('|---|---:|---:|---:|---:|');
    for (final e in byStage.entries) {
      final b = e.value;
      sb.writeln('| ${e.key} | ${b.calls} | ${b.inputTokens}/${b.outputTokens} | '
          '${ModelPricing.formatDuration(b.duration)} | ${b.costLabel} |');
    }
    sb.writeln('| **total** | ${total.calls} | ${total.inputTokens}/${total.outputTokens} | '
        '${ModelPricing.formatDuration(total.duration)} | ${total.costLabel} |');
    if (byProvider.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('Per provider: ${byProvider.entries.map((e) => '${e.key} ${e.value.calls} call(s) ${e.value.costLabel}').join(' · ')}');
    }
    return sb.toString();
  }
}
