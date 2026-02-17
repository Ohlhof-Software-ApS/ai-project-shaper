The integration tests MUST explicitly run on device ID `4BD2E989-D9C7-4A9A-9121-0FCAC4221077` (iPhone 16 Plus Simulator).
-A specific job named 'Setup QA Test Driver' (or similar) MUST appear in the job list during the QA flow, replacing the silent background execution.
-A specific job named 'Run Integration Tests on [Device Name]' MUST appear in the job list, showing 'Running' state while `flutter drive` is active.
-The execution job result MUST contain the full test log in a markdown file.
-Visual screenshot review jobs MUST still appear and function correctly, spawned dynamically during the test execution job.
-The flow MUST NOT proceed to summarization until the test execution job completes successfully.