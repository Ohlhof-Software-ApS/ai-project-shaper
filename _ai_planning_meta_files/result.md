# Plan Implementation

I have tackled the requirements by splitting them into three main areas of modification.

## 1. AI Data Source Factory Update

I added support for a distinct "Image Generation" provider in `AiSourceFactory`. This allows the user to select one AI for general tasks (coding, planning) and a different one specifically for creating images. This mirrors the `preferred()` logic but introduces `preferredImageGenerator()`.

## 2. UI Updates in Code Assistant Page

I updated the `AiCodeAssistantPage` to:
- Include a new dropdown menu in the Artwork Pipeline section to select the **Image Generation AI**.
- Update the `_createImageGenerator` method to utilize `AiSourceFactory.preferredImageGenerator()` instead of the general provider.
- Update the `_runArtworkPipeline` to specifically use the image generator for the creation steps, while keeping the prompt crafting/imagination on the general provider.

## 3. Workflow Orchestrator Logic

I overhauled the `WorkflowOrchestrator` to:
- **Sequential Image Generation:** The `_handleImageGenerations` method now processes image requests one by one instead of in parallel.
- **Retry Logic:** Added a retry mechanism that attempts up to 5 times with a 3-second delay if an image generation job fails.
- **Image Provider Usage:** Explicitly uses `AiSourceFactory.preferredImageGenerator()` for assets generated during the flow.
- **Pub Get Optimization:** Moved `_runFlutterPubGet` out of the loop to run only once at the very end of the cycle. 
- **FVM Support:** Updated `_runFlutterPubGet` to detect an `.fvm` directory and run `fvm flutter pub get` if present.

## 4. Acceptance Criteria

The acceptance criteria have been formulated to verify the sequential execution, the retry behavior upon failure (simulated or real), the separation of AI providers in the UI, and the correct execution of the pub get command at the end of the flow.