String currentGlobalEditorRootPath = '/Users/frankohlhof/Development/internal/ai_project_shaper';

const String kAiProjectsFolderPath = '/Users/frankohlhof/Development/ai_projects';

const kUnknown = 'unknown';

const kOpenAiApiKey = String.fromEnvironment('OPEN_AI_KEY', defaultValue: kUnknown);
const kBlackForestAiApiKey = String.fromEnvironment('BF_AI_KEY', defaultValue: kUnknown);
//TODO Add a public constant for the planning meta folder name so it can be reused across the codebase. Name it kPlanningMetaDir and set it to '_ai_planning_meta_files'. Place it near other constants for discoverability.
