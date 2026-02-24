The `ProjectFile` class exists in `project_snapshot_context.dart` and `ProjectSnapshotContext` has a `coreFiles` property.
-`ProjectSnapshotBuilder.buildStructuredCoreSnapshot` correctly returns a list of `ProjectFile` objects by reading files from the directory.
-`OpenAiRequestPayload` dynamically builds an `input` array. If `conversationHistory` is provided, it is prepended. If `projectFiles` are provided, they are added as objects with `type: 'input_file'` inside the user message.
-`OpenAiDataSource.genericPrompt` accurately maps the raw JSON history into OpenAI's `role` ('assistant' or 'user') and `content` array format.
-`GeminiRequestPayload` correctly builds the `contents` array by prepending `conversationHistory` and natively maps `projectFiles` into text parts.
-`GeminiDataSource.genericPrompt` accurately maps the raw JSON history into Gemini's `role` ('model' or 'user') and `parts` array format.
-All `AiDataSource` implementations (`OpenAiDataSource`, `GeminiDataSource`, `BlackForestDatasourceImpl`) have updated method signatures accepting `List<ProjectFile>? projectFiles`.
-Legacy AI request payload classes accept `projectFiles` in their constructors and pass them down to `OpenAiRequestPayload`.