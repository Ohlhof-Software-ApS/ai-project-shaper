import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';

/// Result of the wp_execute stage: whole files + parked manual tasks + summary.
///
/// IMPORTANT: the generated code is NOT persisted by this result. It lives in
/// [output] and reaches disk only through WorkPlanFileApplier (user click or
/// auto-run). What this result persists is meta only: the output JSON
/// (`wp_03_output.json`, re-readable via WorkPlanStore) and a summary report.
class WpExecutionResult extends PersistableResult {
  final String planId;
  final int wpIndex;
  final String wpTitle;
  final WpExecutionOutput output;
  final String _ts;

  /// Filled by the UI/service after inspection and after apply.
  List<FileApplyInspection>? inspections;
  WorkPlanApplyReport? applyReport;

  WpExecutionResult({
    required this.planId,
    required this.wpIndex,
    required this.wpTitle,
    required this.output,
    required super.commitMessage,
    super.rawJson,
  }) : _ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());

  /// Meta-store relative path of the persisted output (stored on the WP).
  String get outputFileRel => WorkPlanStore.wpOutputFileRel(planId, wpIndex);

  String get _metaDir => '$kPlanningMetaDir/${WorkPlanStore.workPlanDirRel(planId)}';

  bool get hasFiles => output.files.isNotEmpty;

  bool get isApplied => applyReport?.wroteAnything ?? false;

  @override
  Map<String, String> filesToPersist() {
    return {
      '$kPlanningMetaDir/$outputFileRel': output.toPrettyJson(),
      '$kPlanningMetaDir/${WorkPlanStore.wpSummaryFileRel(planId, wpIndex)}': summaryMarkdown(),
    };
  }

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['$_metaDir/wp_${wpIndex.toString().padLeft(2, '0')}_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String summaryMarkdown() {
    final sb = StringBuffer()
      ..writeln('# WP $wpIndex — $wpTitle')
      ..writeln()
      ..writeln('## Files (${output.files.length})');

    if (output.files.isEmpty) {
      sb.writeln('(no files returned)');
    } else {
      for (final f in output.files) {
        sb.writeln('- `${f.fileName}` (${f.lineCount} lines)');
      }
    }

    sb
      ..writeln()
      ..writeln('## Summary')
      ..writeln(output.summary.trim().isEmpty ? '(none)' : output.summary.trim());

    if (output.manualTasks.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Parked manual tasks');
      for (final t in output.manualTasks) {
        sb.writeln('- [ ] $t');
      }
    }

    final report = applyReport;
    if (report != null) {
      sb
        ..writeln()
        ..writeln('---')
        ..writeln()
        ..write(report.toMarkdown());
    }

    return sb.toString();
  }
}
