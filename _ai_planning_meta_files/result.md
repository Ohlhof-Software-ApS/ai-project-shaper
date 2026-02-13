# QA Review Plan

The existing tests show good coverage, but lack visual verification for key UI components. Integration tests should be updated to include screenshot tests after significant UI state changes.

## Tasks

*   **integration_test/app_test.dart:** Add screenshot tests for login flow, dashboard rendering, and settings page.
*   **widget_test.dart:** Review existing widget tests and ensure they cover all UI components. Add tests for new UI elements.
*   **test/data/git_service_test.dart:** Implement unit tests for edge cases in GitService, such as handling invalid git repositories or network errors.
