### Implementation Plan: Multi-Config, Scope Picker Removal, and Auto-Warn

**Overview**
This plan removes the fragile "pick scope folder" feature and replaces it with a robust, config-driven approach. It introduces support for multiple configuration files, allowing users to switch between them. It also adds an "auto-warn" feature to inspect snapshots before jobs are dispatched.

**Task Splitting and Token Management**
As requested to manage output size and avoid context limit crashes, this implementation is split into iterations. 

*This first iteration focuses on:*
1. Stripping the "pick scope folder" UI and logic from the main `AiCodeAssistantPage`.
2. Updating `ProjectConfigProvider` to correctly resolve and expose multiple core folders and throw explicit errors on invalid configs.
3. Enhancing the `ProjectConfigEditorPage` with a dropdown to switch configs and a dialog to create new ones.
4. Adding the `autoWarn` logic to the `AssistantWorkflowService` entry points.

*Next Iteration (to be prompted by the Reviewer):*
- Propagating the `autoWarn` logic deeply into `WorkflowOrchestrator` for the Update and Review loop.
- Passing a frozen `ProjectConfigSnapshot` through the orchestration to guarantee config immutability during a run.
- Updating `AiCodeJobManager`, `TaskApplicator`, and Data Sources to strictly use the new multiple core folders list.