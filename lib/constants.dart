String currentGlobalEditorRootPath = '/Users/frankohlhof/Development/internal/ai_project_shaper';

const String kAiShaperProjectRootPath = '/Users/frankohlhof/Development/internal/ai_project_shaper';

const String kAiProjectsFolderPath = '/Users/frankohlhof/Development/ai_projects';

const String kScreenshotFolderPath = '/Users/frankohlhof/Development/screenshots';

const kUnknown = 'unknown';

const kEmptyCm = 'empty commit message';

const kOpenAiApiKey = String.fromEnvironment('OPEN_AI_KEY', defaultValue: kUnknown);
const kGeminiApiKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: kUnknown);
const kBlackForestAiApiKey = String.fromEnvironment('BF_AI_KEY', defaultValue: kUnknown);

/// Centralized folder name for planning/meta markdown files
/// All generated .md files without an explicit folder will be routed here.
const String kPlanningMetaDir = '_ai_planning_meta_files';

/// Legacy runtime location marker from early QA runtime iterations.
///
/// This constant is intentionally kept for compatibility with older references,
/// but it must not be used as a template source location anymore.
/// Runtime template sources are resolved exclusively from
/// [kQaRuntimeTemplateSourceRootRelativePath].
@Deprecated(
  'Legacy marker only. Runtime template sources are loaded exclusively from '
  'kQaRuntimeTemplateSourceRootRelativePath.',
)
const String kQaRuntimeTemplateRootRelativePath = 'integration_test';

/// Single source of truth for QA runtime template source files.
///
/// Runtime templates are authored under `lib/qa_runtime_templates` in this tool
/// project and copied into target projects by the runtime installer.
const String kQaRuntimeTemplateSourceRootRelativePath = 'lib/qa_runtime_templates';

/// Runtime manifest written into target projects after installer runs.
const String kQaRuntimeManifestFileName = '.ai_shaper_qa_runtime.json';

/// Target path (relative to target project root) for the exploratory QA test.
const String kQaRuntimeExploratoryTestTargetRelativePath = 'integration_test/ai_integration_test.dart';

/// Target path (relative to target project root) for the test driver.
const String kQaRuntimeDriverTargetRelativePath = 'test_driver/ai_shaper_driver.dart';

/// Target folder where exploratory runtime artifacts are written by the runtime test.
const String kQaRuntimeReportsDirRelativePath = 'integration_test/qa_runtime_reports';

/// Marker prefix printed by runtime loop for structured events.
const String kQaRuntimeEventMarker = 'AI_SHAPER_RUNTIME_EVENT:';

/// Marker prefix printed by driver when a screenshot is persisted.
const String kQaRuntimeScreenshotMarker = 'AI_SHAPER_SCREENSHOT:';

/// Marker prefix printed by runtime loop at the end with report metadata.
const String kQaRuntimeReportMarker = 'AI_SHAPER_RUNTIME_REPORT:';
