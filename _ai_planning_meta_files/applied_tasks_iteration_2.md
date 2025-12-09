# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In the AppBar provider menu in AiCodeAssistantPage, allow users to attempt selecting unavailable providers so the SnackBar warning is actually shown and the previous valid selection remains active. - Locate the PopupMenuButton<AiProvider> inside AppBar.actions. - In itemBuilder, for each PopupMenuItem<AiProvider>, remove the property `enabled: AiSourceFactory.isAvailable(p)` so items are always selectable. - Keep the existing lock icon to signal unavailable providers visually. - Keep the onSelected guard as-is: it checks `AiSourceFactory.isAvailable(choice)` and, if false, shows a SnackBar and returns without applying the selection. - This change meets the acceptance criteria: attempts to switch are prevented and a SnackBar warns about the missing key.
