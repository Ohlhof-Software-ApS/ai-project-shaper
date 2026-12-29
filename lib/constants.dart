String currentGlobalEditorRootPath = '/Users/frankohlhof/Development/internal/ai_project_shaper';

const String kAiShaperProjectRootPath = '/Users/frankohlhof/Development/internal/ai_project_shaper';

const String kAiProjectsFolderPath = '/Users/frankohlhof/Development/ai_projects';

const String kScreenshotFolderPath = '/Users/frankohlhof/Development/screenshots';

const kUnknown = 'unknown';

const kEmptyCm = 'empty commit message';

const kOpenAiApiKey = String.fromEnvironment('OPEN_AI_KEY', defaultValue: kUnknown);
const kGeminiApiKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: kUnknown);
const String kClaudeApiKey = String.fromEnvironment('CLAUDE_API_KEY', defaultValue: kUnknown);

const String kLyceumApiKey = String.fromEnvironment('LYCEUM_API_KEY', defaultValue: kUnknown);

/// Centralized folder name for planning/meta files (conversations, work
/// plans, results). Lives in the workspace meta store, never inside repos.
const String kPlanningMetaDir = '_ai_planning_meta_files';

const kMaxContextImages = 2000;
