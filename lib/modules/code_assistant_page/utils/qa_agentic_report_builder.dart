import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

class QaAgenticRunMetadata {
  final String sessionId;
  final String targetRoot;
  final String scenario;
  final String goal;
  final String deviceId;
  final String deviceName;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int exitCode;

  const QaAgenticRunMetadata({
    required this.sessionId,
    required this.targetRoot,
    required this.scenario,
    required this.goal,
    required this.deviceId,
    required this.deviceName,
    required this.startedAt,
    required this.finishedAt,
    required this.exitCode,
  });

  Duration get duration => finishedAt.difference(startedAt);

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'targetRoot': targetRoot,
        'scenario': scenario,
        'goal': goal,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'startedAt': startedAt.toIso8601String(),
        'finishedAt': finishedAt.toIso8601String(),
        'durationMs': duration.inMilliseconds,
        'exitCode': exitCode,
      };
}

class QaAgenticTimelineEvent {
  final DateTime timestamp;
  final String type;
  final String message;
  final Map<String, dynamic>? data;

  const QaAgenticTimelineEvent({
    required this.timestamp,
    required this.type,
    required this.message,
    this.data,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'type': type,
        'message': message,
        if (data != null) 'data': data,
      };
}

class QaAgenticScreenshotReview {
  final String path;
  final String reviewInstruction;
  final int? score;
  final bool? passed;
  final String summary;
  final String? errorMessage;

  const QaAgenticScreenshotReview({
    required this.path,
    required this.reviewInstruction,
    this.score,
    this.passed,
    required this.summary,
    this.errorMessage,
  });

  Map<String, dynamic> toJson() => {
        'path': path,
        'reviewInstruction': reviewInstruction,
        'score': score,
        'passed': passed,
        'summary': summary,
        'errorMessage': errorMessage,
      };
}

class QaAutoFixTriggerPayload {
  final bool shouldTrigger;
  final String reason;
  final Map<String, dynamic> payload;

  const QaAutoFixTriggerPayload({
    required this.shouldTrigger,
    required this.reason,
    this.payload = const {},
  });

  Map<String, dynamic> toJson() => {
        'shouldTrigger': shouldTrigger,
        'reason': reason,
        'payload': payload,
      };
}

class QaAgenticRunReport {
  final QaAgenticRunMetadata metadata;
  final bool passed;
  final List<QaAgenticTimelineEvent> timeline;
  final List<QaAgenticScreenshotReview> screenshotReviews;
  final List<String> suspectedCauses;
  final QaAutoFixTriggerPayload autoFixTrigger;

  const QaAgenticRunReport({
    required this.metadata,
    required this.passed,
    required this.timeline,
    required this.screenshotReviews,
    required this.suspectedCauses,
    required this.autoFixTrigger,
  });

  Map<String, dynamic> toJson() => {
        'metadata': metadata.toJson(),
        'passed': passed,
        'timeline': timeline.map((e) => e.toJson()).toList(),
        'screenshotReviews': screenshotReviews.map((e) => e.toJson()).toList(),
        'suspectedCauses': suspectedCauses,
        'autoFixTrigger': autoFixTrigger.toJson(),
      };

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Agentic QA Report')
      ..writeln()
      ..writeln('- Session ID: `${metadata.sessionId}`')
      ..writeln('- Target Root: `${metadata.targetRoot}`')
      ..writeln('- Device: ${metadata.deviceName} (${metadata.deviceId})')
      ..writeln('- Started: ${metadata.startedAt.toIso8601String()}')
      ..writeln('- Finished: ${metadata.finishedAt.toIso8601String()}')
      ..writeln('- Duration: ${metadata.duration.inSeconds}s')
      ..writeln('- Exit Code: ${metadata.exitCode}')
      ..writeln('- Scenario: ${metadata.scenario.isEmpty ? '(none)' : metadata.scenario}')
      ..writeln('- Goal: ${metadata.goal.isEmpty ? '(none)' : metadata.goal}')
      ..writeln('- Verdict: **${passed ? 'PASSED' : 'FAILED'}**')
      ..writeln()
      ..writeln('## Screenshot Reviews');

    if (screenshotReviews.isEmpty) {
      sb.writeln('- No screenshot reviews were produced.');
    } else {
      for (final r in screenshotReviews) {
        sb.writeln('- `${r.path}`');
        sb.writeln('  - instruction: ${r.reviewInstruction}');
        sb.writeln('  - score: ${r.score?.toString() ?? 'n/a'}');
        sb.writeln('  - passed: ${r.passed?.toString() ?? 'unknown'}');
        sb.writeln('  - summary: ${r.summary}');
        if ((r.errorMessage ?? '').isNotEmpty) {
          sb.writeln('  - error: ${r.errorMessage}');
        }
      }
    }

    sb.writeln();
    sb.writeln('## Suspected Causes');
    if (suspectedCauses.isEmpty) {
      sb.writeln('- none');
    } else {
      for (final c in suspectedCauses) {
        sb.writeln('- $c');
      }
    }

    sb.writeln();
    sb.writeln('## Auto-fix Trigger');
    sb.writeln('- shouldTrigger: ${autoFixTrigger.shouldTrigger}');
    sb.writeln('- reason: ${autoFixTrigger.reason}');
    if (autoFixTrigger.payload.isNotEmpty) {
      sb.writeln('- payload:');
      sb.writeln('```json');
      sb.writeln(const JsonEncoder.withIndent('  ').convert(autoFixTrigger.payload));
      sb.writeln('```');
    }

    sb.writeln();
    sb.writeln('## Action Timeline');
    if (timeline.isEmpty) {
      sb.writeln('- No timeline events captured.');
    } else {
      for (final e in timeline) {
        sb.writeln('- ${e.timestamp.toIso8601String()} • ${e.type} • ${e.message}');
      }
    }

    return sb.toString();
  }
}

class QaAgenticReportBuilder {
  QaAgenticReportBuilder._();

  static QaAgenticRunReport build({
    required QaAgenticRunMetadata metadata,
    required bool passed,
    required List<QaAgenticTimelineEvent> timeline,
    required List<QaAgenticScreenshotReview> screenshotReviews,
    required List<String> suspectedCauses,
    required QaAutoFixTriggerPayload autoFixTrigger,
  }) {
    return QaAgenticRunReport(
      metadata: metadata,
      passed: passed,
      timeline: List<QaAgenticTimelineEvent>.from(timeline),
      screenshotReviews: List<QaAgenticScreenshotReview>.from(screenshotReviews),
      suspectedCauses: List<String>.from(suspectedCauses),
      autoFixTrigger: autoFixTrigger,
    );
  }

  static QaAgenticReportResult toResult({
    required QaAgenticRunReport report,
    required String rawExecutionLog,
    required String commitMessage,
  }) {
    return QaAgenticReportResult(
      report: report,
      rawExecutionLog: rawExecutionLog,
      commitMessage: commitMessage,
    );
  }
}

class QaAgenticReportResult extends PersistableResult {
  final QaAgenticRunReport report;
  final String rawExecutionLog;

  QaAgenticReportResult({
    required this.report,
    required this.rawExecutionLog,
    required super.commitMessage,
  });

  @override
  Map<String, String> filesToPersist() {
    final folder = '$kPlanningMetaDir/qa_agentic_${report.metadata.sessionId}';
    return {
      '$folder/report.md': report.toMarkdown(),
      '$folder/report.json': const JsonEncoder.withIndent('  ').convert(report.toJson()),
      '$folder/raw_execution.log': rawExecutionLog,
      '$folder/auto_fix_trigger_payload.json':
          const JsonEncoder.withIndent('  ').convert(report.autoFixTrigger.toJson()),
    };
  }
}
